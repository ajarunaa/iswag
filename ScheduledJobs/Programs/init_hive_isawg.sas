
/* Create ISAWG table on the Data Lake 
James Keirstead
12 July 2016
*/
libname dl_out odbc datasrc="Data_Lake" schema="keirsj_scratch"; 

/*
Initialise the ISAWG table on HIVE

@param dsn the two-level data source name
@param wipe if true (default), then all rows in the existing table are wiped.  
*/
%macro init_hive_isawg(dsn, wipe = 1);

     %if &wipe = 1 %then %do;

        %put Deleting &dsn..;

        /* For some reason, PROC SQL; DELETE FROM dl_out.isawg; QUIT; doesn't work */
        proc datasets library = dl_out;
            delete isawg;
        run;
            
     %end;
     
    %if NOT %sysfunc(exist(&dsn)) %then %do;
       
        %put Creating &dsn..;

        /* To create the ISAWG table */
        proc sql;
        create table &dsn 
            (
            SessionPartitionKey int,
            SessionID int,
            UCINumber char(20),
            SessionAssessmentComponentID int,
            Alpha float(8),    
            Beta float(8),
            ncomps int,
            UsedMarks float(8),
            ISAWG float(8),
            EISAWG float(8),
            ISAWG_run_time date format datetime22.3,
            CandidateNumber int,
            CentreNumber char(6)
        );
        quit;

    %end;

%mend;

%init_hive_isawg(dl_out.ISAWG)




