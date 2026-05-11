/*
*saving CML creadential to be able to connect to DHS schema on the datalake;
%_CA_Save_ClouderaPW(username, password);
*/

/*
Purpose:
Reads in user's Cloudera Workload User Name and encoded Password and assigns user specified non-prd Cloudera libraries.
Values for User name and encoded password are read from a user-specific dataset called cloudera_pw.
NOTE: Run autocall macro _CA_Save_ClouderaPW to create cloudera_pw.

Parameters:
libref the library name
schema_name the schema

Example:
%assign_nonprd_clouderalib(entries, ar_dhs_entries);
*/

%macro assign_nonprd_clouderalib(libref, schema_name);

FILENAME ammacros "E:\SASDATA\CA_AutoCallMacros";
%include ammacros ('macro_CA_Processing_ReadClouderaPW.sas');

%local ClouderaUser ClouderaPW;
/* Initialising these variables in the scope of this macro enables the inner macro
   to write to them, and we can read them here afterwards. However, they will not be
   available outside the scope of this macro. */
%_CA_Processing_ReadClouderaPW;

%if %length(&ClouderaUser.) > 0 and %length(&ClouderaPW.) > 0 %then %do;
	%let libref=&libref;
	%let schema_name=&schema_name;
	LIBNAME &libref. ODBC  DATASRC=CI_nonprd  SCHEMA=&schema_name.  USER="&ClouderaUser"  PASSWORD="&ClouderaPW" ;
    %end;

%mend assign_nonprd_clouderalib;

*assigning  to the DHS datalake database;
%assign_nonprd_clouderalib(cie, cie);

*testing access to one of the Data lake table;
proc sql outobs=10;
create table bid as 
select *
from cie.dhs_cand_automarked_item_marks;
quit;

*need to reassign the library to ISP UAT beforehand;
libname db_ca meta library = "UAT_ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "UAT_ISPWarehouse_Session";
libname db_qp meta library = "UAT_ISPWarehouse_QuestionPapers";
libname db_sd meta library = "UAT_ISPWarehouse_StaticData";


%let sessionID=19822;
%let spk=2502;

*finding out the DHS components present in UAT;
proc sql noprint;
    create table compo as
    select distinct
        sac.SessionPartitionKey,
		sac.SessionID,
        sac.SessionAssessmentComponentID,
		sac.AssessmentComponentID,
        ac.AssessmentCode,
        ac.ComponentID,
		ac.ComponentName,
		av.AssessmentName
    from db_s.SessionAssessmentComponents sac
        inner join db_qp.AssessmentComponents ac
            on sac.AssessmentComponentID = ac.AssessmentComponentID
		inner join db_QP.AssessmentVersions as av
			on ac.AssessmentCode=av.AssessmentCode
    where
        sac.SessionPartitionKey = &spk
        and sac.SessionID = &SessionID
		and ac.AssessmentCode in ('0625', '0455','0452', '8021')
		and ac.ComponentID in ('17', '27');
quit;





*going through the ISAWG outputs interactively to check them for the 2 DHS componets;

data bid_marks0; set marks0;
where SessionAssessmentComponentID in (1589881, 1589882);
run;
*unscaledmarks present for both components;

data bid_marks; set marks;
where SessionAssessmentComponentID in (1589881, 1589882);
run;
*unscaledmarks still present for both components;

data bid_alllinksets1; set alllinksets1;
where SessionAssessmentComponentID in (1589881, 1589882);
run;
*these 2 DHS components are linkset 4;

data bid_keepsacs; set keepsacs;
where SessionAssessmentComponentID in (1589881, 1589882);
run;
*component still here so they :
		- have at least 20 people
		- have linked sets consisting of multiple assessments
; 

data bid_marks2; set marks2;
where SessionAssessmentComponentID in (1589881, 1589882);
run;


*looking at what other components the DHS candidate have (compo 1589881); 
data bid_marks3; set marks2;
where linkset=4 and SessionAssessmentComponentID in (1589881);
run; 

proc sql;
create table count_n_compo as
select a.candidatenumber, a.centrenumber, a.SessionAssessmentComponentID as sacid1, b.SessionAssessmentComponentID  as sacid2, 
a.UnscaledMarks as mark1, b.UnscaledMarks as mark2, count(b.SessionAssessmentComponentID) as count,
case when a.SessionAssessmentComponentID ne b.SessionAssessmentComponentID then 1 else 0 end as diff_compo
from bid_marks3 as a
left join (select * from marks2 where linkset=4) as b
on a.candidatenumber = b.candidatenumber
and a.centrenumber = b.centrenumber
group by a.candidatenumber, a.centrenumber
;quit;

proc sort data=count_n_compo out=count_n_compo_nodup;
by candidatenumber centrenumber descending diff_compo;
run;
proc sort data=count_n_compo_nodup nodupkey;
by candidatenumber centrenumber ;run;
proc freq data=count_n_compo_nodup;table count ;run;
proc freq data=count_n_compo_nodup;where count>1;table  sacid2;run;


*looking at what other components the DHS candidate have (compo 1589882); 
data bid_marks3; set marks2;
where linkset=4 and SessionAssessmentComponentID in (1589882);
run;

proc sql;
create table count_n_compo as
select a.candidatenumber, a.centrenumber, a.SessionAssessmentComponentID as sacid1, b.SessionAssessmentComponentID  as sacid2, 
a.UnscaledMarks as mark1, b.UnscaledMarks as mark2, count(b.SessionAssessmentComponentID) as count,
case when a.SessionAssessmentComponentID ne b.SessionAssessmentComponentID then 1 else 0 end as diff_compo
from bid_marks3 as a
left join (select * from marks2 where linkset=4) as b
on a.candidatenumber = b.candidatenumber
and a.centrenumber = b.centrenumber
group by a.candidatenumber, a.centrenumber
;quit;
proc sort data=count_n_compo out=count_n_compo_nodup;
by candidatenumber centrenumber descending diff_compo;
run;
proc sort data=count_n_compo_nodup nodupkey;
by candidatenumber centrenumber ;run;
proc freq data=count_n_compo_nodup;table count;run;
proc freq data=count_n_compo_nodup;where count>1;table  sacid2;run;

data bid_marks2; set allisawgs_19822_4;
where eisawg ne .;
run;

/*

*  118 candidates takes 1589881
*  75 candidates takes 1589882
*  52 takes both DHS components
*  candidates with DHS entries do not take any paper component

This means that only 52 candidates will have an external ISAWG and 
this external ISAWG will be exclusively based on the other DHS component mark.

so the code runs fine but:
*  the fact that ISAWG for DHS component only rely on a few candidates with the other DHS components might create issues
further done the line with MM scaling services
*  We cannot test how this is working with a combinaison of paper and digital but I think this should be fine
*/

*testing running the master code for June 25 (only changing the libname to point to UAT ISP)
code runs fine - checking this is expected output for the 2 DHS compo;
data bid; set db_rs.ISAWG_coversheet;
where sessionid=&sessionID and SessionAssessmentComponentID in (1589881, 1589882);
run;
data bid2; set bid;
where eisawg ne .;
run;