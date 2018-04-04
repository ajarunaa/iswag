**Macros to look for links (i.e. common candidates) between assessment components in the ISAWG data;
**Can also find ALL components either directly or indirectly connected to a gicen components;
**Or find subgroups of components that are all interconnected together;

**Macro to find direct connections with an individual SACID (sacnum is just the order of the SACID in the data);
**compdata is a dataset of SessionAssessmentComponentIDs and UCInumbers;
**sacfreqdata is a list of the frequency of SessionAssessmentComponentIDs within compdata;
%macro findlink(sacnum,compdata,sacfreqdata);
data tempsacfreq;set &sacfreqdata;sacnum=_N_;run;
proc sql noprint; select sessionassessmentcomponentid into :currsac 
	from tempsacfreq where sacnum=&sacnum;quit;
proc sql noprint;
create table links as
	select 	a.sessionassessmentcomponentid, 
		b.sacid2, count(b.id2) as nlink
from (select sessionassessmentcomponentid, ucinumber as id1 
			from &compdata where sessionassessmentcomponentid=&currsac) a,
	(select sessionassessmentcomponentid as sacid2, ucinumber as id2 
			from &compdata where sessionassessmentcomponentid ne &currsac) b
where a.id1=b.id2
group by a.sessionassessmentcomponentid, b.sacid2;
quit;
%mend;

**Macro to find all connections between all components in a component data set;
**Works by looping through components and calling the findlink macro;
**Is quite slow to use;
%macro findalllinks(compdata,sacfreqdata);
data tempsacfreq;set &sacfreqdata;sacnum=_N_;run;
proc sql noprint; select max(sacnum) into :nsacid from tempsacfreq;quit;
%put The number of sacids is &nsacid;
%findlink(1,&compdata,&sacfreqdata);
data alllinks;set links;run;
%do i=2 %to &nsacid;
%findlink(&i,&compdata,&sacfreqdata);
data alllinks;set alllinks links;run;
%end;
run;
%mend;

**Macro to get number of observations in a data set (used inside the next method);
**Creates the macro variables "nobs" which is the number of cases in the data set given as the input;
%macro obsnvars(ds);
   %global dset nvars nobs;
   %let dset=&ds;

  %let dsid = %sysfunc(open(&dset));

   %if &dsid %then
	   %do;
 	     %let nobs =%sysfunc(attrn(&dsid,nobs));
  	    %let nvars=%sysfunc(attrn(&dsid,nvars));
   	   %let rc = %sysfunc(close(&dsid));
   		%end;

   %else %put open for data set &dset failed - %sysfunc(sysmsg());

%mend obsnvars;

**Macro to find everything linked either directly or indirectly to a given sac within a data set;
**Works by finding all directly linked components, then adding all (remaining) components linked to those already linked, 
**...and so on until convergence;
**variables:
 - minlinkn - The number of candidates in common in order to call two components "linked"
 - compsdata - Something similar to CandidateComponment results containing 
			SessionAssessmentComponentIDs and UciNumbers
 - sacnum - Integer saying which largest SAC we'll start with - e.g. 1 means taking the largest SACID in the data
 - outlist1 - Where to save the list of SACIDs that are all linked together
 - outset2 - Where to save the remnant of compsdata consisting only of unlinked components;
%macro FindExtendedLinks(minlinkn,compsdata,sacnum,outlist1,outset2);

proc freq data=&compsdata noprint;
	table SessionAssessmentComponentID/out=tempsacfreq (drop=Percent);run;
proc sort data=tempsacfreq;by descending count;run;
data tempsacfreq;set tempsacfreq;sacnum=_N_;run;
proc sql noprint; select sessionassessmentcomponentid into :currsac 
	from tempsacfreq where sacnum=&sacnum;quit;

data set1;set &compsdata;where sessionassessmentcomponentid=&currsac;run;
data set2;set &compsdata;where sessionassessmentcomponentid ne &currsac;run;
***;
%let size1=1;
%let newsize1=2;

%DO %WHILE (&size1<&newsize1); 
****;
proc sql noprint;create table existing 
	as select unique sessionassessmentcomponentid, 1 as linkind from set1;run;
proc sql noprint;
create table links as
	select 	a.sacid1,b.sessionassessmentcomponentid, count(b.id2) as nlink, 1 as linkind
from (select sessionassessmentcomponentid as sacid1, ucinumber as id1 from set1) a,
	(select sessionassessmentcomponentid, ucinumber as id2 from set2) b
where a.id1=b.id2
group by a.sacid1, b.sessionassessmentcomponentid;
quit;
proc sql noprint;create table links2 as
select unique SessionAssessmentComponentID, linkind from 
	(select SessionAssessmentComponentID,linkind from existing union
		(select SessionAssessmentComponentID,linkind from links where nlink>=&minlinkn)
		);
quit;
proc sql noprint;
create table newsets as
	select 	&compsdata..sessionassessmentcomponentid, ucinumber, linkind
from &compsdata left join links2
	on &compsdata..sessionassessmentcomponentid=links2.sessionassessmentcomponentid;
quit;
****;
data newset1;set newsets;where linkind=1;drop linkind;run;
data newset2;set newsets;where linkind=.;drop linkind;run;

%obsnvars(set1);
%let size1=&nobs;
%put Number of observations in set 1 is &size1;
%obsnvars(newset1);
%let newsize1=&nobs;
%put Number of observations in new set 1 is &newsize1;

****;
data set1;set newset1;run;
data set2;set newset2;run;
***;
%END;

proc freq data=set1 noprint;
	table SessionAssessmentComponentID/out=&outlist1(drop=COUNT PERCENT);
data &outset2;set set2;run;

%mend;

**Same macro again but this time starts from a specific SACID;
%macro FindExtendedLinksSACID(minlinkn,compsdata,sacid,outlist1,outset2);
data set1;set &compsdata;where sessionassessmentcomponentid=&sacid;run;
data set2;set &compsdata;where sessionassessmentcomponentid ne &sacid;run;
***;
%let size1=1;
%let newsize1=2;

%DO %WHILE (&size1<&newsize1); 
****;
proc sql noprint;create table existing 
	as select unique sessionassessmentcomponentid, 1 as linkind from set1;run;
proc sql noprint;
create table links as
	select 	a.sacid1,b.sessionassessmentcomponentid, count(b.id2) as nlink, 1 as linkind
from (select sessionassessmentcomponentid as sacid1, ucinumber as id1 from set1) a,
	(select sessionassessmentcomponentid, ucinumber as id2 from set2) b
where a.id1=b.id2
group by a.sacid1, b.sessionassessmentcomponentid;
quit;
proc sql noprint;create table links2 as
select unique SessionAssessmentComponentID, linkind from 
	(select SessionAssessmentComponentID,linkind from existing union
		(select SessionAssessmentComponentID,linkind from links where nlink>=&minlinkn)
		);
quit;
proc sql noprint;
create table newsets as
	select 	&compsdata..sessionassessmentcomponentid, ucinumber, linkind
from &compsdata left join links2
	on &compsdata..sessionassessmentcomponentid=links2.sessionassessmentcomponentid;
quit;
****;
data newset1;set newsets;where linkind=1;drop linkind;run;
data newset2;set newsets;where linkind=.;drop linkind;run;

%obsnvars(set1);
%let size1=&nobs;
%put Number of observations in set 1 is &size1;
%obsnvars(newset1);
%let newsize1=&nobs;
%put Number of observations in new set 1 is &newsize1;

****;
data set1;set newset1;run;
data set2;set newset2;run;
***;
%END;

proc freq data=set1 noprint;
	table SessionAssessmentComponentID/out=&outlist1(drop=COUNT PERCENT);
data &outset2;set set2;run;

%mend;


***Running through all components in a data set to get a comprehensive grouping of components;
***Components will only be part of the same group (the "linkset") if they are either directly or indirectly linked;

%macro FindLinkedSets(allcompdata,minlinkn,outdata);
%let setnum=1;
**First remove all components with less than minlinkn observations;
**Each of these components will be in their own set;
proc freq data=&allcompdata noprint;
	table SessionAssessmentComponentID/out=&outdata (drop=Percent);run;
data &outdata;set &outdata;where count<&minlinkn;run;
%obsnvars(&outdata);

**If at least one component has been removed;
%if (&nobs>0) %then %do;
data &outdata;set &outdata;Linkset=-1*_N_;drop count;run;
**Make a macro list of these sacids which can be removed before we even start;
proc sql noprint;
 select sessionassessmentcomponentid into :removesacs separated by ',' from &outdata;
quit;
data tempcomps;set &allcompdata;where SessionAssessmentComponentID not in (&removesacs);run;
%FindExtendedLinks(&minlinkn,tempcomps,1,LinkedList,RemainingCompData);
data &outdata;set &outdata (in=a) LinkedList (in=b);if b then Linkset=&setnum;run;
%end;

**If not;
%if (&nobs=0) %then %do;
%FindExtendedLinks(&minlinkn,&allcompdata,1,LinkedList,RemainingCompData);
data &outdata;set LinkedList;Linkset=&setnum;run;
%end;

**If everything is not linked then go in search of more sets;
%obsnvars(RemainingCompData);
%put Number of observations amongst remaining observations is &nobs;

%DO %WHILE (&nobs>0); 
%FindExtendedLinks(&minlinkn,RemainingCompData,1,LinkedList,RemainingCompData);
%let setnum = %eval(&setnum. + 1);
data &outdata;set &outdata (in=a) LinkedList (in=b);if b then Linkset=&setnum;run;
%obsnvars(RemainingCompData);
%put Number of observations amongst remaining observations is &nobs;
%put Number of observations amongst remaining observations is &nobs;
%put Number of observations amongst remaining observations is &nobs;
%put Number of observations amongst remaining observations is &nobs;
%put Number of observations amongst remaining observations is &nobs;
%put Number of observations amongst remaining observations is &nobs;
%END;

%mend;

