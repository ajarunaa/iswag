/*
Macro to calculate the ISAWG for multiple sessions 
*/
%macro process_sessions;
	%do n_sessions = 1 %to &n_sessions;

		%let SessionID = &&SessionID&n_sessions;
		%let Spk = &&spk&n_sessions;
		%let coversheet = &&coversheet&n_sessions;


		/* for testing:
		%let n_sessions=1;
		%let SessionID = 23244;*Nov 2023;
		%let Spk = 2302;
		%let coversheet = 0;
		*/

		%put Running for session &n_sessions SessionID &SessionID and SessionPartitionKey &spk - coversheet=&coversheet;
		/* 
		Get the convergence criteria from refdata
		*/
		proc sql noprint;
		select iterations, ConvergenceCriterion into :iterations trimmed, :convergencecriterion trimmed
		from refdata.included_sessions
		where SessionID = &SessionID
			and coversheet = &coversheet
		;
		quit;

		/*
		Report convergence criteria to the log
		*/
		%put PRINT NOTE: Convergence criteria:;
		%put &=iterations;
		%put &=convergencecriterion;

		/*
		1) Get component data 

		Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components 
		*/
		PROC SQL;
			CREATE TABLE WORK.marks0 AS 
				SELECT DISTINCT t1.SessionAssessmentComponentID, 
					t1.UciNumber, 
					t1.CandidateNumber, 
					t1.CentreNumber, 
					t1.UnscaledMarks
				FROM db_ca.CandidateComponentResults t1, db_s.SessionAssessmentComponents t2
					WHERE (t1.SessionPartitionKey = t2.SessionPartitionKey 
						AND t1.SessionAssessmentComponentID = t2.SessionAssessmentComponentID) 
						AND (t1.SessionPartitionKey = &spk 
						AND t1.UnscaledMarks NOT IS MISSING 
						AND t2.SessionID = &SessionID)
					ORDER BY t1.SessionAssessmentComponentID;
		QUIT;

		*when coversheet are implemented we replace SessionAssessmentComponentID by the SessionAssessmentComponentID for the lead component;
		%if &coversheet=1 %then %do;

			proc sql;
			create table CI_coversheets as
			select *
			from db_rs.CI_coversheets
			where SessionPartitionKey = &spk and SessionID = &SessionID;
			quit;

			proc sql;
			create table WORK.marks as
				select a.*, b.top_lead_sacid
				from marks0 as a
				left join CI_coversheets as b
				on a.SessionAssessmentComponentID = b.SessionAssessmentComponentID
			;quit;

			data marks (drop=top_lead_sacid); set marks;
			if top_lead_sacid ne . then SessionAssessmentComponentID=top_lead_sacid;
			run;

			%let table_name = ISAWG_coversheet;
	

		%end;

		%if &coversheet=0 %then %do;

			data marks; set marks0;run;
			%let table_name = ISAWG;


		%end;

		proc delete data=marks0;run;

		/*
		2) Find the linkedsets (linked by &CommonCandidates common candidates)
		*/
		%let CommonCandidates = .;

		proc sql noprint;
			select CommonCandidates into :CommonCandidates trimmed from refdata.included_sessions
				where SessionID = &SessionID
				and coversheet = &coversheet
			;
		quit;

		%put Running the find_linked_sets macro using &CommonCandidates common candidates;

		%find_linked_sets(marks, &CommonCandidates, AllLinkSets1);

		proc freq data = alllinksets1 noprint;
			table Linkset / out = linksacfreqs;
		run;

		/*
		Get list of components we're actually interested in including:
		- only keep SACIDs with at least 20 people
		- only keep SACIDs within linked sets consisting of multiple assessments
		*/
		proc sql noprint;
			create table keepsacs as
				select alllinksets1.SessionAssessmentComponentID, alllinksets1.linkset
					from alllinksets1, linksacfreqs
						where alllinksets1.linkset = linksacfreqs.linkset
							and alllinksets1.linkset > 0 
							and linksacfreqs.count > 1;
		quit;

		data keeplinks;
			set linksacfreqs;
			where linkset > 0 and count > 1;
		run;

		/*
		Count number of linked sets we need to work through 
		*/
		%let nsets = .;

		proc sql noprint;
			select count(linkset) into :nsets trimmed from keeplinks;
		quit;

		%put There are &nsets linksets to work through;

		%if &nsets > 0 %then
			%do;
				/*
				  Update the markdata and standardise marks
				  Remove components with a standard deviation in scores of zero
				*/
				proc sql noprint;
					create table marks2 as
						select marks.*, 
							keepsacs.linkset, 
							mean(marks.unscaledmarks) as mean1, 
							std(marks.unscaledmarks) as std1
						from marks, keepsacs
							where marks.sessionassessmentcomponentid = keepsacs.sessionassessmentcomponentid
								group by marks.sessionassessmentcomponentid;
				quit;

				data marks2;
					set marks2;
					where std1 > 0;
					unscaledmarks = (unscaledmarks - mean1) / std1;
					drop mean1 std1;
				run;

				/*
				 Initialise the ISAWG data variables
				*/
				data allisawgs;
					retain UciNumber CandidateNumber CentreNumber SessionAssessmentComponentID;
					set marks2(obs = 1);
					keep ucinumber CandidateNumber centrenumber SessionAssessmentComponentID;
				run;

				data allisawgs;
					set allisawgs;
					beta = 1;
					alpha = 1;
					ncomps = 1;
					isawg = 1;
					eisawg = 1;
					isawg_run_time = 10000000;
					SessionPartitionKey = &spk;
					SessionID = &sessionid;

					if beta < 0;
				run;

				/*
				  3-6) Loop through linked sets and produce ISAWGs
				*/
				data keeplinks;
					set keeplinks;
					row = _N_;
				run;

				%process_linked_sets;

				/* 
				  Write data to ISP warehouse research.ISAWG 
				*/

				/*
				      First set together all the linked sets datasets
				*/
				data allisawgs_&SessionID.;
					set allisawgs_&SessionID._:;
				run;

				/* 
				  Delete exisiting records 
				*/
				/* SAS 9.4M7 workaround for ODBC conditional deletions */
				/* Read in password */
				libname pw 'e:\sasdata\CA_Passwords';

				data _null_;
				 set pw.passwords;
				  where Database='ISPWarehouse';
				  call symputx('Password',Password);
				run;

				proc sql;
					connect to odbc
						(dsn="ISPWarehouse_SASAnalystAdmin" user="SASAnalystAdmin" PASSWORD=&Password);
					;
					execute
					(

						delete from Research.&table_name
							where sessionID = &SessionID 
								and SessionPartitionKey = &spk;

					) by odbc;
					disconnect from odbc;
				quit;

				proc sql;
					insert into db_rs.&table_name (
						SessionPartitionKey,
						SessionID,
						UCINumber, 
						CentreNumber,               
						CandidateNumber,
						SessionAssessmentComponentID,
						LinkSet,
						UsedMarks,
						alpha,
						beta,
						isawg,
						ncomps,
						eisawg,
						isawg_run_time)
					select 
						SessionPartitionKey,
						SessionID,
						UCINumber, 
						CentreNumber,
						CandidateNumber,
						SessionAssessmentComponentID,
						LinkSet,               
						UsedMarks,
						alpha,
						beta,
						isawg,
						ncomps,
						eisawg,
						isawg_run_time
					from work.allisawgs_&SessionID.
					;
				quit;

				proc datasets nolist;
					delete sacs marks marks2 alllinksets1 linksacfreqs keeplinks keepsacs allisawgs:;
				run;

				quit;

			%end;
		%else %if &nsets = 0 %then
			%do;
				%put There are &nsets linksets, no ISAWGs will be generated for session &SessionID;

				proc datasets nolist;
				delete sacs marks marks2 alllinksets1 linksacfreqs keeplinks;
				run;

				quit;

			%end;
	%end;
%mend process_sessions;