

/* Edit the cards statement to include which sessions to process ISAWG for*/


/* set path and libnames*/
%let filepath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
libname refdata "&filepath.\Data";


/* Edit Cards with list of Sessions to be processed between particular dates */
data refdata.included_Sessions;
    format SessionID 5. SessionPartitionKey 4. Business_Stream $3. StartDate date9. EndDate date9.;
    input @1 SessionID :5.
        @7 SessionPartitionKey 4.
        @12 Business_Stream  $3.
        @16 StartDate date9. 
        @26 EndDate date9.;
    cards;
3155  1601 OCR 10NOV2016 22MAY2017
3221  1701 OCR 06JAN2017 22MAY2017
10528 1602 CIE 10NOV2016 01JUN2017
10530 1602 CIE 10NOV2016 01JUN2017
14084 1702 CIE 20MAR2017 07JUL2017
14126 1702 CIE 31MAY2017 21OCT2017
3223  1701 OCR 15MAY2017 09OCT2017
3225  1701 OCR 14NOV2017 21MAY2018
14164 1702 CIE 06NOV2017 26MAY2018
14166 1702 CIE 06NOV2017 26MAY2018
3231  1801 OCR 13JAN2018 15JUN2018
14204 1802 CIE 14MAR2018 06JUL2018
;
run;