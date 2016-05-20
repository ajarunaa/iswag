

/* code to add / drop columns from database tables and then to insert new data */

%let pw= /* Get this for the achema of interest from SAS management console */;

libname db_rs meta library = "ISPWarehouse_Research";

data work.isawg(rename=(UnscaledMarks=UsedMarks));
set db_rs.isawg;
run;

/* Note that the table has to be referred to as the database sees it */
/* So use research rather than db_rs */

/* to add table use 

execute (
    alter table research.ISAWG
    add
        businessstreamid char(2)
) by odbc;

*/

proc sql;
 connect to odbc
  (dsn='ISPWarehouse_SASAnalystAdmin' user='SASAnalystAdmin' PASSWORD="&pw");
  ;

execute (
    alter table research.ISAWG
    drop column
        businessstreamid
) by odbc;


disconnect from odbc;
quit;

/* Update metadata */
proc metalib;
omr (library="ISPWarehouse_Research");
update_rule=(delete);
select (isawg);
run;

/*insert data saved in work*/
proc sql;
delete * from db_rs.isawg ;
quit;

/* need to match the order of the columns in the table that youre updating from to
the order of the columns in the able you're updating */
   proc sql;
    insert into db_rs.ISAWG (SessionPartitionKey,
                SessionID,
                UCINumber, 
                SessionAssessmentComponentID,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time,
                UsedMarks)
        select 
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                SessionAssessmentComponentID,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time,
                UsedMarks
        from work.Isawg
    ;
quit;
