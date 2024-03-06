/*
Macros to look for links (i.e. common candidates) between assessment components 
in the ISAWG data.

Macro to get the number of observations in a data set (used inside the next method)
Creates the macro variables "nobs", which is the number of cases in the data set 
given as the input
*/

/* 
Tom Benton
April 2018
*/
%macro get_obs(ds);
    %global dset nvars nobs;
    %let dset = &ds;
    %let dsid = %sysfunc(open(&dset));

    %if &dsid %then
        %do;
            %let nobs =%sysfunc(attrn(&dsid,nobs));
            %let nvars=%sysfunc(attrn(&dsid,nvars));
            %let rc = %sysfunc(close(&dsid));
        %end;
    %else %put open for data set &dset failed - %sysfunc(sysmsg());
%mend get_obs;

/*
Macro to find everything linked either directly or indirectly to a given sac within a data set

Works by finding all directly linked components, then adding all (remaining) components linked to those already linked, 
...and so on until convergence

variables:
@minlinkn   The number of candidates in common in order to call two components "linked"
          (&CommonCandidates)
@compsdata  Something similar to CandidateComponentResults containing 
          SessionAssessmentComponentIDs and UCINumbers
@sacnum     Integer saying which largest SAC we'll start with 
          e.g. 1 means taking the largest SACID in the data
@outlist1   Where to save the list of SACIDs that are all linked together
@outset2    Where to save the remnant of compsdata consisting only of unlinked components
*/



%macro find_extended_links(minlinkn, compsdata, sacnum, outlist1, outset2);

	/* for testing:
	%let compsdata=tempcomps;
	%let sacnum=1;
	%let outlist1=LinkedList;
	%let outset2=RemainingCompData;
	*/
    proc freq noprint data = &compsdata noprint;
        table SessionAssessmentComponentID/out = tempsacfreq (drop = Percent);
    run;

    proc sort data = tempsacfreq;
        by descending count;
    run;

    data tempsacfreq;
        set tempsacfreq;
        sacnum = _N_;
    run;

    proc sql noprint;
        select sessionassessmentcomponentid into :currsac 
            from tempsacfreq where sacnum = &sacnum;
    quit;

    data set1;
        set &compsdata;
        where sessionassessmentcomponentid = &currsac;
    run;

    data set2;
        set &compsdata;
        where sessionassessmentcomponentid ne &currsac;
    run;

    %let size1 = 1;
    %let newsize1 = 2;

    %DO %WHILE (&size1 < &newsize1);

        proc sql noprint;
            create table existing 
                as select unique sessionassessmentcomponentid, 1 as linkind from set1;
        run;

        proc sql noprint;
            create table links as
                select  a.sacid1, 
                        b.sessionassessmentcomponentid, 
                        count(b.id2) as nlink, 1 as linkind
                    from (select sessionassessmentcomponentid as sacid1, 
                                 ucinumber as id1 from set1) a,
                        (select sessionassessmentcomponentid, 
                                ucinumber as id2 from set2) b
                            where a.id1 = b.id2
                                group by a.sacid1, b.sessionassessmentcomponentid;
        quit;

        proc sql noprint;
            create table links2 as
                select unique SessionAssessmentComponentID, linkind from 
                (select SessionAssessmentComponentID,linkind from existing union
                (select SessionAssessmentComponentID,linkind from links where nlink >= &minlinkn)
                    );
        quit;

        proc sql noprint;
            create table newsets as
                select     &compsdata..sessionassessmentcomponentid, ucinumber, linkind
                    from &compsdata left join links2
                        on &compsdata..sessionassessmentcomponentid=links2.sessionassessmentcomponentid;
        quit;

        data newset1;
            set newsets;
            where linkind = 1;
            drop linkind;
        run;

        data newset2;
            set newsets;
            where linkind=.;
            drop linkind;
        run;

        %get_obs(set1);
        %let size1 = &nobs;
        %put Number of observations in set 1 is &size1;

        %get_obs(newset1);
        %let newsize1 = &nobs;
        %put Number of observations in new set 1 is &newsize1;

        data set1;
            set newset1;
        run;

        data set2;
            set newset2;
        run;

    %END;

    proc freq data=set1 noprint;
        table SessionAssessmentComponentID /out = &outlist1(drop = COUNT PERCENT);

    data &outset2;
        set set2;
    run;

    proc datasets nolist;
        delete set1 set2 tempsacfreq newset1 newset2 existing links1 newlinks newsets
    quit;


%mend find_extended_links;

/*
Running through all components in a data set to get a comprehensive grouping of components
Components will only be part of the same group (the "linkset") if they are 
either directly or indirectly linked
*/
%macro find_linked_sets(allcompdata, minlinkn, outdata);
    %let setnum = 1;

	/* for testing:
	%let allcompdata=marks;
	%let minlinkn=&CommonCandidates;
	%let outdata=AllLinkSets1;
	*/

    /*
    First remove all components with less than minlinkn observations;
    Each of these components will be in their own set
    */
    proc freq data = &allcompdata noprint;
        table SessionAssessmentComponentID / out = &outdata (drop = Percent);
    run;

    data &outdata;
        set &outdata;
        where count < &minlinkn;
    run;

    %get_obs(&outdata);
	

    /*
    If at least one component has been removed
        */
    %if (&nobs > 0) %then
        %do;

            data &outdata;
                set &outdata;
                Linkset = -1*_N_;
                drop count;
            run;

            /*
             Make a macro list of these sacids which can be removed before we even start
            */
            proc sql noprint;
                select sessionassessmentcomponentid into :removesacs separated by ',' from &outdata;
            quit;

            data tempcomps;
                set &allcompdata;
                where SessionAssessmentComponentID not in (&removesacs);
            run;

			%get_obs(tempcomps);
	
		    %if (&nobs > 0) %then
		        %do;
	            %find_extended_links(&minlinkn, tempcomps, 1, LinkedList, RemainingCompData);

	            data &outdata;
	                set &outdata (in = a) LinkedList (in = b);

	                if b then
	                    Linkset = &setnum;
	            run;
				%end;

        %end;

    /*
    If not
        */
    %if (&nobs = 0) %then
        %do;
            %find_extended_links(&minlinkn, &allcompdata, 1, LinkedList, RemainingCompData);

            data &outdata;
                set LinkedList;
                Linkset = &setnum;
            run;

        %end;

    /*
    If everything is not linked then go in search of more sets
    */
    %get_obs(RemainingCompData);

    %put Number of observations amongst remaining observations is &nobs;

    %DO %WHILE (&nobs > 0);
        %find_extended_links(&minlinkn, RemainingCompData, 1, LinkedList, RemainingCompData);
        %let setnum = %eval(&setnum. + 1);

        data &outdata;
            set &outdata (in = a) LinkedList (in = b);

            if b then
                Linkset = &setnum;
        run;

        %get_obs(RemainingCompData);
        %put Number of observations amongst remaining observations is &nobs;
    %END;

    proc datasets nolist;
        delete tempcomps linkedlist remainingcompdata;
    quit;

%mend find_linked_sets;