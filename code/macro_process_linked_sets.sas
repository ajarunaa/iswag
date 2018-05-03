
/* 
Tom Benton
April 2018
*/
%macro process_linked_sets;
    %do linkrow = 1 %to &nsets;

        proc sql noprint;
            select linkset into :currlink trimmed from keeplinks where row = &linkrow;
        quit;

        %put Running linkset loop for link &currlink;

        /*
        Main work of creating ISAWGs is here
        */
        data marks3;
            set marks2;
            where linkset = &currlink;
        run;

        %calculate_starting_parameters(marks3, sessionassessmentcomponentid, ucinumber, unscaledmarks, kellyres);

        data work.startpars;
            set kellyres;
            alpha = -NR;
            beta = 1;
            keep SessionAssessmentComponentID alpha beta;
        run;

        %calculate_isawg(marks3, pupisawgs, saccoefs, CompsWithIsawg);

        data allisawgs_&SessionID;
            set allisawgs CompsWithISAWG (in = b);

            if b then
                linkset = &currlink;
        run;

        /* 
        Write compswithisawg dataset to ISP warehouse research.ISAWG 
        */

        /* 
        First delete exisiting records 
        */
        proc sql;
            delete from db_rs.ISAWG
                where sessionID = &SessionID 
                    and SessionPartitionKey = &spk
                    and linkset = &currlink;
        quit;

        proc sql;
            insert into db_rs.ISAWG (
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                CentreNumber,               
                CandidateNumber,
                SessionAssessmentComponentID,
                LinkSet,
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time)
            select 
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                CentreNumber,
                CandidateNumber,
                SessionAssessmentComponentID,
                LinkSet,               
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time
            from work.allisawgs_&SessionID
            ;
        quit;

        proc datasets nolist;   
            delete kellyres startpars compswithisawg pupisawgs links: marks3;
        quit;

    %end;
%mend process_linked_sets;