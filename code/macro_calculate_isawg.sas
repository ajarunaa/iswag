/*
Macro to initialise and iterate through alternating regressions for a given 
data set of component scores. 
This datsset must contain UnscaledMarks, SessionAssessmentComponentID (qualid), UCINumber (pupilid)

Inputs to macro are: 
@dset        The initial data set to work on
@isawgfile  Where to save the file of pupil ISAWGs,
@coeffile   Where to save the file of parameter estimates
@eisawgf    Where to save the file including external isawgs


*/

/* 
Tom Benton
April 2018
*/

%macro calculate_isawg (dset, isawgfile, coeffile, eisawgf);
    /* 
    STANDARDISE UNSCALED MARKS SO ALTERNATING REGRESSION WILL NOT GIVE MORE WEIGHT TO 
    COMPONENTS WITH BIGGER SDS 
    */
    proc sql noprint;
        create table comps as
            select *,
                mean(UnscaledMarks) as rawmean, 
                std(UnscaledMarks) as rawsd, 
                count(UnscaledMarks) as nsac
            from  &dset 
                group by SessionAssessmentComponentID 
                    order by SessionAssessmentComponentID;
    quit;

    /* 
    Standardise the marks 
    */
    data work.comps;
        set comps;
        UnscaledMarks = (UnscaledMarks - rawmean) / rawsd;
    run;

    /* 
    Merge in starting parameters 
    */
    data work.comps;
        merge work.comps (in = a) work.startpars (in = b);
        by SessionAssessmentComponentID;

        if a and b;
    run;

    /* 
    Set up convergence criteria data set 
    */
    data work.converge;
        iters = 0;
        R2chg = 1;
        stop = 0 + (R2chg < 0.00001);

        if iters >= 200 then
            stop = 1;
    run;

    /* 
    Get the convergence criteria from refdata
    */
    proc sql noprint;
        select iterations, ConvergenceCriterion into :iterations, :convergencecriterion
        from refdata.included_sessions
        where SessionID = &SessionID
            and coversheet = &coversheet
        ;
    quit;

    /*
    Report convergence criteria to the log
    */
    %put NOTE: Convergence criteria:;
    %put &=iterations;
    %put &=convergencecriterion;

    proc sql noprint;
        select stop into :stop from converge;
    quit;

    %DO %WHILE (&stop < 1);

        /*
        REGRESSION 1 FOR EACH PUPIL AND SET ABILITIES TO EQUAL REGRESSION COEFFICIENTS 
        Regression in SQL 
        */
        proc sql noprint;
            create table comps1 as 
                select a.*, ((bybar - babar) / bbbar) as isawg
                    from (select UCINumber,
                        CandidateNumber,
                        CentreNumber, 
                        SessionAssessmentComponentID, 
                        UnscaledMarks, mean(UnscaledMarks * beta) as bybar, 
                        mean(beta * alpha) as babar, 
                        mean (beta * beta) as bbbar 
                    from comps group by UCINumber) a

                    order by SessionAssessmentComponentID;
        quit;

        /*
         REGRESSION 2 FOR EACH SessionAssessmentComponentID 
         AND SET LOADINGS TO EQUAL REGRESSION COEFFICIENTS
         Regression in SQL */
        proc sql noprint;
            create table work.comps2 as 
                select a.*, 
                    ((yxbar - ybar * xbar) / (x2bar - xbar * xbar)) as beta, 
                    (ybar - xbar * (yxbar - ybar * xbar) / (x2bar - xbar * xbar)) as alpha
                from 
                    (
                select UCINumber, 
                    CandidateNumber,
                    CentreNumber,
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    isawg, 
                    mean(UnscaledMarks * isawg) as yxbar, 
                    mean(UnscaledMarks) as ybar, 
                    mean(isawg) as xbar, 
                    mean(isawg * isawg) as x2bar
                from comps1 
                    group by SessionAssessmentComponentID
                    ) a
                        order by UCINumber;
        quit;

        /*
        Reinitialise 
        */
        data work.comps;
            set work.comps2;
            resid2 = (UnscaledMarks - alpha - beta * isawg) ** 2;
        run;

        /**Update convergence info */
        proc means noprint data = work.comps sum;
            var resid2;
            output out = ssq(drop = _type_ _freq_) sum = ssq;
        run;

        /*
        Current convergence if ssq reduces by less than 0.01% or if already done 200 iterations 
        */
        data work.converge;
            merge work.converge work.ssq;
            iters = iters + 1;

            if iters > 1 then
                R2chg = (last - ssq) / last;
            last = ssq;

            /*original*/
            *stop = 0 + (R2chg < 0.0001);
            /*fairly strict */
            stop = 0 + (R2chg < &convergencecriterion);

            /*strict*/
            *stop = 0 + (R2chg < 0.0000005);
            if iters >= &iterations then
                stop = 1;
            drop ssq;
        run;

        proc sql noprint;
            select stop into :stop from work.converge;
        quit;

    %END;

    /*
    Update ISAWG one final time and store things needed to calculate external ISAWG 
    */
    proc sql noprint;
        create table work.&eisawgf as 
            select a.*, 
                ((bybar - babar) / bbbar) as isawg
            from (
                select UCINumber, 
                    CandidateNumber,
                    CentreNumber,
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    beta, 
                    alpha, 
                    mean(UnscaledMarks * beta) as bybar, 
                    mean(beta * alpha) as babar, 
                    mean (beta * beta) as bbbar,
                    count(beta) as ncomps 
                from work.comps where beta ne . 
                    group by UCINumber
                ) a
                    order by SessionAssessmentComponentID;
    quit;

    /*
    Calculate external isawgs 
    */
    data work.&eisawgf;
        set work.&eisawgf;

        /*
        Calculate bits contributing to external isawg 
        */
        if ncomps > 1 then
            bybarA = (ncomps * bybar - UnscaledMarks * beta) / (ncomps - 1);

        if ncomps > 1 then
            babarA = (ncomps * babar - alpha * beta) / (ncomps - 1);

        if ncomps > 1 then
            bbbarA = (ncomps * bbbar - beta * beta) / (ncomps - 1);

        /*calculate the external isawg itself */
        if ncomps > 1 then
            Eisawg = ((bybarA - babarA) / bbbarA);
    run;

    /*
    Standardise isawgs and adjust component parameters (and external isagws) accordingly 
    */
    proc means data = work.&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out = mab(drop = _type_ _freq_) 
            mean = isawg 
            n = ncomp;
    run;

    proc means data = mab mean std noprint;
        var isawg;
        output 
            out = meanab(drop = _type_ _freq_) 
            mean = mab 
            std = sdab;
    run;

    proc sql noprint;
        select mab into :mab from meanab;
    quit;

    proc sql noprint;
        select sdab into :sdab 
            from meanab;
    quit;

    data work.&eisawgf;
        set work.&eisawgf;
        isawg = (isawg - &mab) / &sdab;
        eisawg = (eisawg - &mab) / &sdab;
        alpha = alpha + beta * &mab;
        beta = beta * &sdab;
    run;

    /*
    Check correlation between internal and external isawg
    */
    proc corr noprint data = work.&eisawgf;
        var isawg Eisawg;
    run;

    /*
    Save a file of isawgs and check this has the correct mean and SD 
    */
    proc means noprint data = work.&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out = work.&isawgfile(drop = _type_ _freq_) 
            mean = isawg 
            n = ncomp;
    run;

/*    proc means noprint data = work.&isawgfile;*/
/*        var isawg;*/
/*    run;*/

    /*
    Check alpha and betas reflect correct regression parameters 
    */
    data work.&eisawgf;
        set work.&eisawgf;
        predictions = alpha + beta * isawg;
    run;

    proc reg noprint data = work.&eisawgf;
        model UnscaledMarks = predictions;
    run;

    /*
    Coefficients may not be exactly 0 and 1 as the isawg is the last thing that was updated 
    rather than alpha and beta. Should be (very) close however.
    */
    data work.&eisawgf (keep =  SessionPartitionKey SessionID UCINumber CandidateNumber CentreNumber SessionAssessmentComponentID UsedMarks alpha beta isawg ncomps eisawg isawg_run_time);
        set work.&eisawgf (rename = (UnscaledMarks = UsedMarks));
        isawg_run_time = datetime();
        SessionPartitionKey = &spk;
        SessionID = &sessionid;
    run;

    proc sort data = work.&eisawgf out = work.&eisawgf;
        by UCINumber SessionAssessmentComponentID;
    run;

    proc datasets nolist;
        delete meanab comps comps1 comps2 converge mab ssq;
    quit; 

%mend calculate_isawg;