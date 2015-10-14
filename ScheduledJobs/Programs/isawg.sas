/**********************************************************************
/* Code to generate TCB's Instant Summary of Achievement without Grades
/* In progress....														
***********************************************************************/

/*remove this line later....*/
proc datasets lib=work kill noprint;
quit;

* Define libnames;
* Assign a temporary libname for development work;

/*libname temp "E:\SASDATA_DEV\ARD\UserFolders\klirni";*/

libname db_ca meta library = "ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "ISPWarehouse_Session";
libname db_qp meta library = "ISPWarehouse_QuestionPapers";
libname db_sd meta library = "ISPWarehouse_StaticData";
libname db_rs meta library = "ISPWarehouse_Research";

* Define session partitionkey and sessionid for which code should be run;
%let spk=1502;
%let sessid=5804;

* Get session assessment component ids of interest;
/*Added line to get Assessment Component ID to merge later*/

proc sql NOPRINT;
	CREATE TABLE sacs AS
		SELECT	SessionAssessmentComponentID,
			AssessmentComponentID
		FROM db_s.SessionAssessmentComponents 
			WHERE SessionPartitionKey=&spk
				AND sessionid=&sessid
			ORDER BY SessionAssessmentComponentID;
quit;


* Put SessionAssessmentComponentIDs into a macro variable;

%let SACList=.;

proc sql NOPRINT;
	SELECT DISTINCT SessionAssessmentComponentID 
		INTO :SACList separated by " "
			FROM sacs
	;
quit;

%put (&SACList);


**Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components;

proc sql NOPRINT;
	CREATE TABLE comps0 AS  
		SELECT SessionAssessmentComponentID, 
			UCINumber, 
			UnscaledMarks,
			count(UnscaledMarks) AS npupincomp 
		FROM db_ca.CandidateComponentResults 
			WHERE SessionPartitionKey=&spk AND UnscaledMarks ne .
				AND SessionAssessmentComponentID 
				IN (&SACList)
			GROUP BY SessionAssessmentComponentID
				ORDER BY SessionAssessmentComponentID
	;
quit;

/* Count overall number of marks received */
proc sql NOPRINT;
	SELECT count(UnscaledMarks) INTO :countmarks 
		FROM db_ca.CandidateComponentResults 
			WHERE SessionPartitionKey=&spk 
				AND UnscaledMarks ne .
				AND SessionAssessmentComponentID IN (&SACList)
	;
quit;

PROC SQL NOPRINT;
	CREATE TABLE Absent AS
		SELECT UCINumber,
		    	AbsentInd
		FROM db_ca.CandidateComponentResults
			WHERE AbsentInd='Y' 
				AND SessionPartitionKey=&spk 
				AND SessionAssessmentComponentID=1387173;
run;

*perc = &countmarks/&entries;

/*Starting rules in order for this code to be automatically run in any session. 
We talked about having at least half of the total marks expected from a session being available 
in the ISP warehouse before it starts. 
This would need to include marks from coursework and controlled assessments as well as 
things that get marked by us. */

/* Need to know number of entries, so that can start running when a certain number of results are in */

/* Entries – basically the total number of records in CandidateAssessmentEntries for the 
relevant SessionPartitionKey and SessionID, where IsDeletedFromSource <> 1 */

/* but does this need to be by component? */

/* proc print data=db_ca.CandidateAssessmentEntries (firstobs=100 obs=120);
run;*/


proc sql noprint;
 	CREATE TABLE CountEntries AS
	SELECT	DISTINCT BusinessStreamID,
           			 SessionPartitionKey,
					 SessionID,
				     AssessmentCode,
    		         count(UCINumber) AS CountEntries 
    FROM db_ca.CandidateAssessmentEntries
    WHERE SessionPartitionKey=&spk 
      AND SessionID=&sessid 
      AND IsDeletedFromSource ne 1
	GROUP BY AssessmentCode
    ORDER BY CountEntries
	;
quit;

/* count all entries */
/*proc sql noprint;
    SELECT count(Ucinumber) INTO :entries 
    FROM db_ca.CandidateAssessmentEntries
    WHERE SessionPartitionKey=&spk 
      AND SessionID=&sessid 
      AND IsDeletedFromSource ne 1;
quit;

&entries;*/


/* Now need to get count of how many results are in by assessment code*/
/* but have by sessionassessmentcomponentid !!  */
/* Get the Session Assessment Component ID for the AssessmentCode to enable merging of entries 
and results*/

/*Get the corresponding AssessmentCode for the SessionAssessmentComponentID */
PROC SQL;
	CREATE TABLE getsacid AS 
		SELECT DISTINCT t1.AssessmentComponentID, 
			t1.AssessmentCode, 
			t1.ComponentID, 
			t2.SessionAssessmentComponentID
		FROM db_qp.AssessmentComponents t1
			INNER JOIN WORK.SACS t2 ON (t1.AssessmentComponentID = t2.AssessmentComponentID)
				ORDER BY t2.SessionAssessmentComponentID;
QUIT;

/*Now merge AssessmentCode onto SessionAssessmentComponentID where we have the number of marks,
 so can merge onto the entries table*/
/* was counting by assessment code, but this was too many cf entries*/
PROC SQL;
	CREATE TABLE countmarks AS 
		SELECT DISTINCT 
			t1.SessionAssessmentComponentID, 
			t1.npupincomp, 
			t2.AssessmentComponentID, 
			t2.AssessmentCode
		FROM WORK.COMPS0 t1
			INNER JOIN WORK.GETSACID t2 ON 
				(t1.SessionAssessmentComponentID = t2.SessionAssessmentComponentID);
QUIT;


/* Now work out % marks in by those entered */
/* Use the max number of marks  in a session assessment component id as the number of marks in?
/*cant sum all as this was giving too many results */
/* Works for some, but there are lots where the percentage is very low */
/* So, how to fix??? */

PROC SQL;
	CREATE TABLE perc AS 
		SELECT DISTINCT t1.AssessmentCode, 
			max(t2.npupincomp) AS Grades, 
			t1.CountEntries,
			calculated Grades/t1.CountEntries AS Perc
		FROM WORK.COUNTENTRIES t1
			INNER JOIN WORK.countmarks t2 ON (t1.AssessmentCode = t2.AssessmentCode)
				GROUP BY t1.AssessmentCode
					ORDER BY Perc;
QUIT;



***Only keep components done by at least 10 pupils;
data comps0;
	set comps0;
	where npupincomp>=10;
run;

**Make a file of initial parameter estimates;
**(alternatively could use existing ones if these were stored);
data startpars;
	set sacs;
	alpha=0;
	beta=1;
	keep SessionAssessmentComponentID alpha beta;
run;

**Macro to initialise and iterate through alternating regressions for a given data set of component scores;
**This datsset must contain UnscaledMarks, SessionAssessmentComponentID (qualid), UCINumber (pupilid);
**inputs to macro are 
	the initial data set to work on, 
	where to save the file of pupil ISAWGs,
	where to save the file of parameter estimates
	and where to save the file including external isawgs;

/****to track length of time taken to converge*/
%let start = %sysfunc(putn(%sysfunc(datetime()),datetime21.2));

%macro iterate (dset, isawgfile, coeffile, eisawgf);
	**STANDARDISE UNSCALED MARKS SO ALTERNATING REGRESSION WILL NOT GIVE MORE WEIGHT TO 
	COMPONENTS WITH BIGGER SDS;
	proc sql noprint;
		create table comps as
			select 	*,
				mean(UnscaledMarks) as rawmean, 
				std(UnscaledMarks) as rawsd, 
				count(UnscaledMarks) as nsac
			from  &dset 
				group by SessionAssessmentComponentID 
					order by SessionAssessmentComponentID;
	quit;

	*Standardise the marks;
	data comps;
		set comps;
		UnscaledMarks=(UnscaledMarks-rawmean)/rawsd;
	run;

	*Merge in starting parameters;
	data comps;
		merge comps (in=a) startpars (in=b);
		by SessionAssessmentComponentID;

		if a and b;
	run;

	**Set up convergence criteria data set;
	data converge;
		iters=0;
		R2chg=1;
		stop=0+(R2chg<0.00001);

		if iters>=200 then
			stop=1;
	run;

	proc sql noprint;
		select stop into :stop from converge;
	quit;

	%DO %WHILE (&stop<1);

		***REGRESSION 1 FOR EACH PUPIL AND SET ABILITIES TO EQUAL REGRESSION COEFFICIENTS;
		**Regression in SQL;
		proc sql noprint;
			create table comps1 as 
				select a.*, ((bybar-babar)/bbbar) as isawg
					from (select UCINumber, 
						SessionAssessmentComponentID, 
						UnscaledMarks, mean(UnscaledMarks*beta) as bybar, 
						mean(beta*alpha) as babar, 
						mean (beta*beta) as bbbar 
					from comps group by UCINumber) a

					order by SessionAssessmentComponentID;
		quit;

		***REGRESSION 2 FOR EACH SessionAssessmentComponentID AND SET LOADINGS TO EQUAL REGRESSION COEFFICIENTS;
		**Regression in SQL;
		proc sql noprint;
			create table comps2 as 
				select a.*, 
					((yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as beta, 
					(ybar-xbar*(yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as alpha
				from 
					(
				select UCINumber, 
					SessionAssessmentComponentID, 
					UnscaledMarks, 
					isawg, 
					mean(UnscaledMarks*isawg) as yxbar, 
					mean(UnscaledMarks) as ybar, 
					mean(isawg) as xbar, 
					mean(isawg*isawg) as x2bar
				from comps1 
					group by SessionAssessmentComponentID
					) a
						order by UCINumber;
		quit;

		**Reinitialise;
		data comps;
			set comps2;
			resid2=(UnscaledMarks-alpha-beta*isawg)**2;
		run;

		**Update convergence info;
		proc means data=comps sum;
			var resid2;
			output out=ssq(drop=_type_ _freq_) sum=ssq;
		run;

		*current convergence if ssq reduces by less than 0.01% or if already done 200 iterations;
		data converge;
			merge converge ssq;
			iters=iters+1;

			if iters>1 then
				R2chg=(last-ssq)/last;
			last=ssq;
			stop=0+(R2chg<0.0001);

			if iters>=200 then
				stop=1;
			drop ssq;
		run;

		proc sql noprint;
			select stop into :stop from converge;
		quit;

	%END;

	**Update ISAWG one final time and store things needed to calculate external ISAWG;
	proc sql noprint;
		create table &eisawgf as 
			select a.*, 
				((bybar-babar)/bbbar) as isawg
			from (
				select UCINumber, 
					SessionAssessmentComponentID, 
					UnscaledMarks, 
					beta, 
					alpha, 
					mean(UnscaledMarks*beta) as bybar, 
					mean(beta*alpha) as babar, 
					mean (beta*beta) as bbbar,
					count(beta) as ncomps 
				from comps where beta ne . 
					group by UCINumber
				) a
					order by SessionAssessmentComponentID;
	quit;

	*calculate external isawgs;
	data &eisawgf;
		set &eisawgf;

		*calculate bits contributing to external isawg;
		if ncomps>1 then
			bybarA=(ncomps*bybar-UnscaledMarks*beta)/(ncomps-1);

		if ncomps>1 then
			babarA=(ncomps*babar-alpha*beta)/(ncomps-1);

		if ncomps>1 then
			bbbarA=(ncomps*bbbar-beta*beta)/(ncomps-1);

		*calculate the external isawg itself;
		if ncomps>1 then
			Eisawg=((bybarA-babarA)/bbbarA);
	run;

	**Standardise isawgs and adjust component parameters (and external isagws) accordingly;
	proc means data=&eisawgf noprint nway;
		class UCINumber;
		var isawg;
		output 
			out=mab(drop=_type_ _freq_) 
			mean=isawg 
			n=ncomp;
	run;

	proc means data=mab mean std noprint;
		var isawg;
		output 
			out=meanab(drop=_type_ _freq_) 
			mean=mab 
			std=sdab;
	run;

	proc sql noprint;
		select mab into :mab from meanab;
	quit;

	proc sql noprint;
		select sdab into :sdab 
			from meanab;
	quit;

	data &eisawgf;
		set &eisawgf;
		isawg=(isawg-&mab)/&sdab;
		eisawg=(eisawg-&mab)/&sdab;
		alpha=alpha+beta*&mab;
		beta=beta*&sdab;
	run;

	**Check correlation between internal and external isawg;
	proc corr data=&eisawgf;
		var isawg Eisawg;
	run;

	**save a file of isawgs and check this has the correct mean and SD;
	proc means data=&eisawgf noprint nway;
		class UCINumber;
		var isawg;
		output 
			out=&isawgfile(drop=_type_ _freq_) 
			mean=isawg 
			n=ncomp;
	run;

	proc means data=&isawgfile;
		var isawg;
	run;

	**Check alpha and betas reflect correct regression parameters;
	data &eisawgf;
		set &eisawgf;
		predictions=alpha+beta*isawg;
	run;

	proc reg data=&eisawgf;
		model UnscaledMarks=predictions;
	run;

	**coefficients may not be exactly 0 and 1 as the isawg is the last thing that was updated rather than alpha and beta;
	**should be (very) close however;
	***display the beta and m coefficients;
	proc sort data=&eisawgf(keep=SessionAssessmentComponentID alpha beta) out=&coeffile nodupkey;
		by SessionAssessmentComponentID;
	run;

	proc print data=&coeffile;
		var SessionAssessmentComponentID alpha beta;
	run;

	data &eisawgf;
		set &eisawgf;
		keep UCINumber SessionAssessmentComponentID UnscaledMarks alpha beta isawg ncomps eisawg;
	run;

	proc sort data=&eisawgf;
		by UCINumber SessionAssessmentComponentID;
	run;

%mend;

**Run the macro;
%iterate(comps0,pupisawgs,saccoefs,CompsWithIsawg);

* %macro iterate (dset, isawgfile, coeffile, eisawgf);

/**** create data set with store of isags for each pupil ****/

/*- probably want column here  which gives the date of the run where the
 isawg for each pupil is stored*/
/*Pupisawgs is a store of isags by UCINumber, also gives the number of components
based on */

data results;
 set pupisawgs;
output;
run;

/* Create table which stores the estimates of alpha and beta from the previous run - then 
  feed these into the code for the next run */

/**** Create data set with info on convergence ****/
/* Include */
/* Execution ID*/
/* Number of marks available */
/* ???? */
/* Time taken to converge */

/*TS code to get sequential ID*/
 /* Get MM run id */
 /*  proc sql noprint;
   select max(MM_run_id) into :prev_runid from db_res.MarkerMon_CM_ExecutionLog;
   quit;
   %if %eval(&prev_runid=.) %then %let prev_runid=0;
   %let mm_runid=%eval(&prev_runid+1);
   %put &mm_runid;*/

/*TS code to create dataset and then append it */
/*
data status;
MM_run_id=&MM_runid;
MM_run_time=symgetn('mstarttime');
ODS_ETLLoadIDLastUpdated_QPIG=&m_etlloadid;
ODS_ETLLoadTimeLastUpdated_QPIG=&m_etlloadtime;
SessionPartitionKey=&mSessionPartitionKey;
SessionID=&mSessionID;
end_time=symgetn('mendtime');
process_time=end_time-MM_run_time; * in seconds;

n_batches=symgetn('number_batches');
n_live_mark=symgetn('n_live_mark');
n_live_agg=symgetn('n_live_agg');
n_seed_mark=symgetn('n_seed_mark');
n_def_mark=symgetn('n_def_mark');
distinct_markers=symgetn('distinct_markers');
distinct_sac=symgetn('distinct_sac');
complete_batches=symgetn('complete_batches');
new_compl_batches=symgetn('n_new_c_batch');

format MM_run_time end_time ODS_ETLLoadTimeLastUpdated_QPIG DATETIME22.3;

output;
run;

%macro append_status;
* Add the figures for the latest run to the status table;
%if %eval(&mLogtodb=1) %then %do;
	libname db_write meta library="ISPWarehouse_Research"; 
	proc append base=db_Write.MarkerMon_CM_ExecutionLog data=status;
	run;
%end;
%mend;
%append_status;

*/
