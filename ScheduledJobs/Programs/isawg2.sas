**New approach to ISAWG calculation:
**1) Get components within a session and spk;
**2) Find linked sets (increase minimum size for inclusion from 10 to 20 - just for speed);
**3) Loop through linked sets that have more than one component...
**4) Use analytical kelly method to get starting values for alpha parameters;
**5) Use iterative method to get ISAWG;
**6) Save;

libname A_CA meta library="ISPWarehouse_CandidateAssessment";
libname A_S meta library="ISPWarehouse_Session";
libname A_QP meta library="ISPWarehouse_QuestionPapers";
libname A_SD meta library="ISPWarehouse_StaticData";
libname A_RS meta library="ISPWarehouse_Research";

**INCLUDE MACROs (first one is already in gitlab project "equating using-cocomponents" - may be worth duplicating);
%include "\\filestorage\xStream\ARD\CIE\Co-component equating\equating-using-cocomponents\ISAWGequateOverSessions\Connected components macros.sas";
%include "\\filestorage\asmntdir\RD\Internal\Active Projects\2017-18\RP17-18_D1_improved_analytics_psychometrics_in CambridgeInternational\D1.3\BenchCentVsISAWG\ISAWGMacro.sas";
%include "\\filestorage\asmntdir\RD\Internal\Active Projects\2017-18\RP17-18_D1_improved_analytics_psychometrics_in CambridgeInternational\D1.3\BenchCentVsISAWG\KellyMacro.sas";

**SET PARAMETERS HERE AS WELL AS FOLDER WHERE OUTPUT WILL BE STORED;
%let spk=1302;
%let sessionid=5782;
%let outisawg=RevisedCreateISAWGscieN13;
libname out1 "\\filestorage\asmntdir\RD\Internal\Active Projects\2017-18\RP17-18_D1_improved_analytics_psychometrics_in CambridgeInternational\D1.3\BenchCentVsISAWG";
**;

*1) Get component data;
proc sql noprint;
create table marks as
select 	compres.sessionassessmentcomponentid, compres.ucinumber, compres.unscaledmarks,
	compres.centrenumber, compres.candidatenumber
from (select sessionassessmentcomponentid, ucinumber, centrenumber, candidatenumber, unscaledmarks 
			from A_CA.CandidateComponentResults where sessionpartitionkey=&spk) compres,
	(select * from A_S.SessionAssessmentComponents where sessionpartitionkey=&spk) sacs
where compres.sessionassessmentcomponentid=sacs.sessionassessmentcomponentid
	and sacs.sessionpartitionkey=&spk
	and sacs.sessionid=&sessionid
	and compres.unscaledmarks ne . ;
quit;
*Remove duplicates (if any);
proc sort data=marks nodupkey;by SessionAssessmentComponentID ucinumber;run;

**2) Find the linkedsets (linked by 20 common candidates);
%FindLinkedSets(marks,20,AllLinkSets1);
proc freq data=alllinksets1 noprint;table Linkset/out=linksacfreqs;run;
**Get list of components we're actually interested in including;
proc sql noprint;create table keepsacs as
select alllinksets1.SessionAssessmentComponentID, alllinksets1.linkset
from alllinksets1, linksacfreqs
where alllinksets1.linkset=linksacfreqs.linkset
	and alllinksets1.linkset>0 /*only keep SACIDs with at least 20 people*/
	and linksacfreqs.count>1 /*only keep SACIDs within linked sets consisting of multiple assessments*/;
quit;
data keeplinks;set linksacfreqs;where linkset>0 and count>1;run;
*Count number of linked sets we need to work through;
proc sql noprint;select count(linkset) into :nsets from keeplinks;quit;
%put &nsets;

**Update the markdata and standardise marks;
**Remove components with a standard deviation in scores of zero;
proc sql noprint;
create table marks2 as
select 	marks.*, keepsacs.linkset, mean(marks.unscaledmarks) as mean1, std(marks.unscaledmarks) as std1
from marks, keepsacs
where marks.sessionassessmentcomponentid=keepsacs.sessionassessmentcomponentid
group by marks.sessionassessmentcomponentid;
quit;
data marks2;set marks2;where std1>0;unscaledmarks=(unscaledmarks-mean1)/std1;drop mean1 std1;run;
proc freq data=marks2;table linkset;run;

**Initialise the ISAWG data variables;
data allisawgs;
retain UciNumber CandidateNumber CentreNumber SessionAssessmentComponentID;
set marks2(obs=1);
keep ucinumber CandidateNumber centrenumber SessionAssessmentComponentID;
run;
data allisawgs;set allisawgs;
beta=1;alpha=1;ncomps=1;isawg=1;eisawg=1;isawg_run_time=10000000;
SessionPartitionKey=&spk;SessionID=&sessionid;
if beta<0;
run;

*3-6) Loop through linked sets and produce ISAWGs;
data keeplinks;set keeplinks;row=_N_;run;

%macro linksetloop;
%do linkrow=1 %to &nsets;
proc sql noprint;select linkset into :currlink from keeplinks where row=&linkrow;quit;
%put &currlink;

***;
***;
**Main work of creating ISAWGs is here;
data marks3;set marks2;where linkset=&currlink;run;
%KellyMethod(marks3,sessionassessmentcomponentid,ucinumber,unscaledmarks,kellyres);
data work.startpars;set kellyres;alpha=-NR;beta = 1;
keep SessionAssessmentComponentID alpha beta;
run;

%iterate(marks3, pupisawgs, saccoefs, CompsWithIsawg);
data allisawgs;set allisawgs CompsWithISAWG (in=b);
if b then linkset=&currlink;
run;
***;
***;

%end;
%mend;
%linksetloop;

data out1.&outisawg;set allisawgs;run;
