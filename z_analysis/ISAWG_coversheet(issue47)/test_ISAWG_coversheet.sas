libname db_rs meta library = "ISPWarehouse_Research";

%let SessionID = 23244;*Nov 2023;
%let Spk = 2302;

/*
data myfiles.isawg_no_cov_old; set db_rs.isawg;
where SessionID=&SessionID and SessionPartitionKey=&Spk;
run;
data myfiles.isawg_no_cov_new; set db_rs.isawg;
where SessionID=&SessionID and SessionPartitionKey=&Spk;
run;
data myfiles.isawg_cov_new; set db_rs.isawg_coversheet;
where SessionID=&SessionID and SessionPartitionKey=&Spk;
run;
*/


data isawg_no_cov_old; set myfiles.isawg_no_cov_old; run;
data isawg_no_cov_new; set myfiles.isawg_no_cov_new; run;
data isawg_cov_new; set myfiles.isawg_cov_new; run;

proc sort data=isawg_no_cov_old; by candidatenumber centrenumber SessionAssessmentComponentID;run;
proc sort data=isawg_no_cov_new; by candidatenumber centrenumber SessionAssessmentComponentID;run;
proc compare base=isawg_no_cov_old compare=isawg_no_cov_new; id candidatenumber centrenumber SessionAssessmentComponentID;run;
/* the results are not exactly the same but the differences are minute, most be linked to the fact that the process is not 100% deterministic*/

*we now compare the values with and without coversheet integration on component without coversheet;
proc sql;
create table CI_coversheets as
select *
from db_rs.CI_coversheets
where SessionPartitionKey = &spk and SessionID = &SessionID;
quit;
data cov1; set CI_coversheets; keep SessionAssessmentComponentID;run;
data cov2; set CI_coversheets; keep top_lead_sacid;run;
data cov2; set cov2; rename top_lead_sacid=SessionAssessmentComponentID;run;
data cov; set cov1 cov2;run;
proc sort data=cov nodupkey; by SessionAssessmentComponentID;run;

proc sort data=isawg_no_cov_new;by SessionAssessmentComponentID;run;
proc sort data=isawg_cov_new;by SessionAssessmentComponentID;run;
data isawg_no_cov_new2; merge isawg_no_cov_new (in=a) cov(in=b);if a and not b;
by SessionAssessmentComponentID;run;
data isawg_cov_new2; merge isawg_cov_new (in=a) cov(in=b);if a and not b;
by SessionAssessmentComponentID;run;

proc sort data=isawg_no_cov_new2; by candidatenumber centrenumber SessionAssessmentComponentID;run;
proc sort data=isawg_cov_new2; by candidatenumber centrenumber SessionAssessmentComponentID;run;
proc compare base=isawg_no_cov_new2 compare=isawg_cov_new2; id candidatenumber centrenumber SessionAssessmentComponentID;run;
*we do have some difference since the linkset are no the same since the number of candidate inside the component change
so will change the linkset;


