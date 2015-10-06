libname A_CA meta library="ISPWarehouse_CandidateAssessment";
libname A_S meta library="ISPWarehouse_Session";
libname A_QP meta library="ISPWarehouse_QuestionPapers";
libname A_SD meta library="ISPWarehouse_StaticData";
libname A_RS meta library="ISPWarehouse_Research";

**define session partitionkey and sessionid for which code should be run;
%let spk=1502;
%let sessid=5804;

proc sql noprint;create table sacs as
select	sacs1.sessionassessmentcomponentid
from A_S.SessionAssessmentComponents sacs1
where sacs1.sessionpartitionkey=&spk
order by sessionassessmentcomponentid;
quit;

**Just get sacid, pupid and unscaled marks for relevant components;
proc sql noprint;
create table comps0 as
select a.sessionassessmentcomponentid as sacid, a.ucinumber as pupid, unscaledmarks as mark,
	count(unscaledmarks) as npupincomp
from (select sessionassessmentcomponentid, ucinumber, unscaledmarks
	from A_CA.CandidateComponentResults where sessionpartitionkey=&spk and unscaledmarks ne .) a,
	sacs b 
where b.sessionassessmentcomponentid=a.sessionassessmentcomponentid
group by a.sessionassessmentcomponentid
order by a.sessionassessmentcomponentid;
quit;
***Only keep components done by at least 10 pupils;
data comps0;set comps0;where npupincomp>=10;run;

**Make a file of initial parameter estimates;
**(alternatively could use existing ones if these were stored);
data startpars;set sacs;alpha=0;beta=1;rename sessionassessmentcomponentid=sacid;keep sessionassessmentcomponentid alpha beta;run;

**Macro to initialise and iterate through alternating regressions for a given data set of component scores;
**This datsset must contain mark, sacid (qualid), pupid (pupilid);
**inputs to macro are 
	the initial data set to work on, 
	where to save the file of pupil ISAWGs,
	where to save the file of parameter estimates
	and where to save the file including external isawgs;
%macro iterate (dset,isawgfile,coeffile,eisawgf);
**STANDARDISE MARKS SO ALTERNATING REGRESSION WILL NOT GIVE MORE WEIGHT TO COMPONENTS WITH BIGGER SDS;
proc sql noprint;create table comps as
select 	%str(&dset).*, mean(mark) as rawmean, std(mark) as rawsd, count(mark) as nsac
from &dset group by sacid order by sacid; quit;
*Standardise the marks;
data comps;set comps;mark=(mark-rawmean)/rawsd;run;
*Merge in starting parameters;
data comps;merge comps (in=a) startpars (in=b);by sacid;if a and b;run;

**Set up convergence criteria data set;
data converge;
iters=0;
R2chg=1;
stop=0+(R2chg<0.00001);
if iters>=200 then stop=1;
run;
proc sql noprint;
select stop into :stop from converge;quit;

%DO %WHILE (&stop<1); 
***REGRESSION 1 FOR EACH PUPIL AND SET ABILITIES TO EQUAL REGRESSION COEFFICIENTS;
**Regression in SQL;
proc sql noprint;create table comps1 as select a.*, ((bybar-babar)/bbbar) as isawg
from (select pupid, sacid, mark, mean(mark*beta) as bybar, mean(beta*alpha) as babar, mean (beta*beta) as bbbar 
	from comps group by pupid) a
order by sacid; quit;

***REGRESSION 2 FOR EACH SACID AND SET LOADINGS TO EQUAL REGRESSION COEFFICIENTS;
**Regression in SQL;
proc sql noprint;create table comps2 as select a.*, ((yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as beta, 
											(ybar-xbar*(yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as alpha
from (select pupid, sacid, mark, isawg, 
	mean(mark*isawg) as yxbar, mean(mark) as ybar, mean(isawg) as xbar, mean(isawg*isawg) as x2bar
	from comps1 group by sacid) a
order by pupid; quit;

**Reinitialise;
data comps;set comps2;resid2=(mark-alpha-beta*isawg)**2;run;
**Update convergence info;
proc means data=comps sum;var resid2;output out=ssq(drop=_type_ _freq_) sum=ssq;run;
data converge;merge converge ssq;iters=iters+1;if iters>1 then R2chg=(last-ssq)/last;last=ssq;
stop=0+(R2chg<0.0001);if iters>=200 then stop=1;*current convergence if ssq reduces by less than 0.01% or if already done 200 iterations;
drop ssq;run;
proc sql noprint;select stop into :stop from converge;quit;
%END;

**Update ISAWG one final time and store things needed to calculate external ISAWG;
proc sql noprint;create table &eisawgf as select a.*, ((bybar-babar)/bbbar) as isawg
from (select pupid, sacid, mark, beta, alpha, mean(mark*beta) as bybar, mean(beta*alpha) as babar, mean (beta*beta) as bbbar,
	count(beta) as ncomps 
	from comps where beta ne . group by pupid) a
order by sacid; quit;

*calculate external isawgs;
data &eisawgf;set &eisawgf;
*calculate bits contributing to external isawg;
if ncomps>1 then bybarA=(ncomps*bybar-mark*beta)/(ncomps-1);
if ncomps>1 then babarA=(ncomps*babar-alpha*beta)/(ncomps-1);
if ncomps>1 then bbbarA=(ncomps*bbbar-beta*beta)/(ncomps-1);
*calculate the external isawg itself;
if ncomps>1 then Eisawg=((bybarA-babarA)/bbbarA);
run;

**Standardise isawgs and adjust component parameters (and external isagws) accordingly;
proc means data=&eisawgf noprint nway;class pupid;var isawg;output out=mab(drop=_type_ _freq_) mean=isawg n=ncomp;run;
proc means data=mab mean std noprint;var isawg;output out=meanab(drop=_type_ _freq_) mean=mab std=sdab;run;
proc sql noprint;select mab into :mab from meanab;quit;
proc sql noprint;select sdab into :sdab from meanab;quit;
data &eisawgf;set &eisawgf;isawg=(isawg-&mab)/&sdab;eisawg=(eisawg-&mab)/&sdab;alpha=alpha+beta*&mab;beta=beta*&sdab;run;

**Check correlation between internal and external isawg;
proc corr data=&eisawgf;var isawg Eisawg;run;

**save a file of isawgs and check this has the correct mean and SD;
proc means data=&eisawgf noprint nway;class pupid;var isawg;output out=&isawgfile(drop=_type_ _freq_) mean=isawg n=ncomp;run;
proc means data=&isawgfile;var isawg;run;

**Check alpha and betas reflect correct regression parameters;
data &eisawgf;set &eisawgf;predictions=alpha+beta*isawg;run;
proc reg data=&eisawgf;model mark=predictions;run;
**coefficients may not be exactly 0 and 1 as the isawg is the last thing that was updated rather than alpha and beta;
**should be (very) close however;

***display the beta and m coefficients;
proc sort data=&eisawgf(keep=sacid alpha beta) out=&coeffile nodupkey;by sacid;run;
proc print data=&coeffile;var sacid alpha beta;run;

data &eisawgf;set &eisawgf;keep pupid sacid mark alpha beta isawg ncomps eisawg;run;
proc sort data=&eisawgf;by pupid sacid;run;
%mend;

**Run the macro;
%iterate(comps0,pupisawgs,saccoefs,CompsWithIsawg);

