/*
Export a sample of the ISAWG data for testing
James Keirstead
17 May 2016
*/

libname research meta library="ISPWarehouse_Research";
%let username = keirsj;
%let filename = \\sdcjntfs03\ZDrive2GigLimit$\&username.\subversion\ARD\Services\InstantSummaryOfAchievement\Trunk\tests\sample-isawg-results.csv;

/*
Export a specified sample of the ISAWG data

@param fn the name of the file where the results will be saved (CSV)
@param n the number of candidate UCI Numbers to sample
@return a selection of rows 
*/
%macro export_isawg_data(fn, n);

    /* Get all of the candidate numbers */
    PROC SQL noprint;
        create table work.__candidates as
            select distinct UciNumber
                from research.ISAWG;
    RUN;
    QUIT;

    /* Extract a sample of these */
    PROC SURVEYSELECT data = work.__candidates 
        method=srs n=&n.
        out = work.__candidates_sample;
    RUN;
    QUIT;

    PROC SQL noprint;
        select catt("'", UCINumber, "'") into :candidates separated by ' '
            from work.__candidates_sample;
    RUN;

    QUIT;

    %put &candidates;

    /* Extract the rows matching this sample */
    PROC SQL noprint;
        create table work.__isawg_results as 
            select * 
                from research.ISAWG
                    where UCINumber IN (&candidates);
    RUN;

    QUIT;

    /* Write to CSV */
    PROC EXPORT data = work.__isawg_results
        outfile = "&fn."
        dbms = csv
        replace;
    RUN;

    QUIT;

    PROC DATASETS library = work;
        delete __candidates __candidates_sample __isawg_results;
    RUN; QUIT; 

%mend;

%export_isawg_data(&filename., 1000);
