libname db_adhoc meta metaout=data library="ISPWarehouse_Adhoc";
proc sql;
create table db_adhoc.ISAWG_over_time
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
    CentreNumber char(6),
    CandidateNumber int,
    SessionAssessmentComponentID int,
    LinkSet int,
    Alpha float(8),    
    Beta float(8),
    NComps int,
    UsedMarks float(8),
    ISAWG float(8),
    EISAWG float(8),
    ISAWG_run_time date format datetime22.3,
    as_at_date date format datetime22.3
);
quit;
proc metalib;
 omr (library="ISPWarehouse_Adhoc" );
 update_rule=(delete);
 select (
     ISAWG_over_time
 );
run;
quit;

