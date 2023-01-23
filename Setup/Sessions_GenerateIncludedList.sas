
/* Edit the cards statement to include which sessions to process ISAWG for*/


/* set path and libnames*/
%let filepath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
libname refdata "&filepath.\Data";


/* Edit Cards with list of Sessions to be processed between particular dates */
data refdata.included_Sessions;
    format  SessionID 5. 
            SessionPartitionKey 4. 
            Business_Stream $3. 
            CommonCandidates 4. 
            Iterations 8.
            ConvergenceCriterion 12.8
            StartDate date9. 
            EndDate date9.;
    input   @1 SessionID 5.
            @7 SessionPartitionKey 4.
            @12 Business_Stream  $3.
            @16 CommonCandidates 4.
            @21 Iterations 8.
            @30 ConvergenceCriterion 12.8
            @43 StartDate date9. 
            @53 EndDate date9.;
    cards;
14204 1802 CIE 20   2000     0.0001       14MAR2018 06JUL2018
14284 1802 CIE 20   2000     0.0001       15MAY2018 22JUN2018
3227  1801 OCR 20   2000     0.0001       15MAY2018 08OCT2018
14244 1802 CIE 20   2000     0.0001       04JUN2018 22OCT2018
14324 1802 CIE 20   2000     0.0001       16OCT2018 28FEB2019
14364 1802 CIE 20   2000     0.0001       16OCT2018 27MAR2019
3229  1801 OCR 20   2000     0.0001       12NOV2018 01JUN2019
3267  1901 OCR 20   2000     0.0001       16JAN2019 15MAY2019
16804 1902 CIE 20   2000     0.0001       18MAR2019 08JUL2019
16844 1902 CIE 20   2000     0.0001       29MAY2019 21OCT2019
3269  1901 OCR 20   2000     0.0001       15MAY2019 11OCT2019
16924 1902 CIE 20   2000     0.0001       25OCT2019 28FEB2020
16884 1902 CIE 20   2000     0.0001       25OCT2019 27MAR2020
3271  1901 OCR 20   2000     0.0001       14NOV2019 01JUN2020
3307  2001 OCR 20   2000     0.0001       20JAN2020 15MAY2020
19718 2002 CIE 20   2000     0.0001       16MAR2020 19MAY2020
19910 2002 CIE 20   2000     0.0001       15OCT2020 28FEB2021
19944 2002 CIE 20   2000     0.0001       15OCT2020 27MAR2021
3421  2001 OCR 20   2000     0.0001       15OCT2020 15MAY2021
3311  2001 OCR 20   2000     0.0001       15OCT2020 15MAY2021
3357  2101 OCR 20   2000     0.0001       20JAN2021 15MAY2021
19720 2102 CIE 20   2000     0.0001       16MAR2021 13JUL2021
19646 2102 CIE 20   2000     0.0001       25MAY2021 17DEC2021
3361  2101 OCR 20   2000     0.0001       15OCT2021 15MAY2022
3461  2101 OCR 20   2000     0.0001       15OCT2021 15MAY2022
19912 2102 CIE 20   2000     0.0001       22OCT2021 25FEB2022
19946 2102 CIE 20   2000     0.0001       29OCT2021 29MAR2022
3359  2201 OCR 20   2000     0.0001       21JAN2022 15MAY2022
19722 2202 CIE 20   2000     0.0001       16MAR2022 05JUL2022
19648 2202 CIE 20   2000     0.0001       17MAY2022 30OCT2022
3375  2201 OCR 20   2000     0.0001       17MAY2022 30OCT2022
19914 2202 CIE 20   2000     0.0001       24OCT2022 27FEB2023
19948 2202 CIE 20   2000     0.0001       01NOV2022 29MAR2023
3363  2201 OCR 20   2000     0.0001       17NOV2022 15MAY2023
3369  2301 OCR 20   2000     0.0001       23JAN2023 15MAY2023
;
run;