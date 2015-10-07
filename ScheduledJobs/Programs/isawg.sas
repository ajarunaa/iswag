/**********************************************************************
/* Code to generate TCB's Instant Summary of Achievement without Grades
/* In progress....														
***********************************************************************/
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
proc sql noprint;
  create table sacs as
    select	SessionAssessmentComponentID
     from db_s.SessionAssessmentComponents 
     where sessionpartitionkey=&spk
	 and sessionid=&sessid
    order by SessionAssessmentComponentID;
quit;


* Put SessionAssessmentComponentIDs into a macro variable;

%let SACList=.;

proc sql noprint;
 select distinct SessionAssessmentComponentID 
            into :SACList separated by " "
			from sacs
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
       WHERE sessionpartitionkey=&spk AND UnscaledMarks ne .
	   and sessionassessmentcomponentid 
  			IN (&SACList)
   GROUP BY sessionassessmentcomponentid
   ORDER BY sessionassessmentcomponentid
;
quit;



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

%macro iterate (dset,isawgfile,coeffile,eisawgf);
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
 if iters>=200 then stop=1;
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
  if iters>1 then R2chg=(last-ssq)/last;
  last=ssq;
  stop=0+(R2chg<0.0001);
  if iters>=200 then stop=1;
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
  if ncomps>1 then bybarA=(ncomps*bybar-UnscaledMarks*beta)/(ncomps-1);
  if ncomps>1 then babarA=(ncomps*babar-alpha*beta)/(ncomps-1);
  if ncomps>1 then bbbarA=(ncomps*bbbar-beta*beta)/(ncomps-1);
  *calculate the external isawg itself;
  if ncomps>1 then Eisawg=((bybarA-babarA)/bbbarA);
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

