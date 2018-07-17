InstantSummaryOfAchievement 2.1.0 (17 July 2018)
===============================================

* Minor edit to use Sessions.SessionAssessmentComponents to extract marks, rather than a macro variable of SessionAssessmentComponentIDs (#11).

* Added a script to run ISAWG for a particular session and save the residuals (#13).


InstantSummaryOfAchievement 2.0.0 (3 May 2018)
===============================================

* Service now uses the Kelly method to generate the starting parameters. ISAWG is only calculated for components which have a minimum number of candidates in linked sets. The number of candidates required in a linked set and the convergence criteria are configurable on a by-session basis (#10).

InstantSummaryOfAchievement 1.3.0 (12 May 2017)
===============================================

* Service now configured to run between specified dates for a given session (#5).

InstantSummaryOfAchievement 1.2.0-0 (22 September 2016)
===============================================

* Added a utility script to calculate the external ISAWG for a custom
  list of excluded components (via Cara Crawford and Tom Benton) (#3).

InstantSummaryOfAchievement 1.1.0 (11 July 2016)
===============================================

* Minor edit to run for multiple sessions and business streams and to
  add CandidateNumber and CentreNumber to the results table.


InstantSummaryOfAchievement 1.0.0 (24 May 2016)
===============================================

* This first version implements the approach outlined in Tom Benton's
  2015 research project report (Y:\RD\Internal\Final
  Reports\2015\TCB_5.10_GradeFreeSummariesOfAchievementv2.pdf). It
  provides a wrapper around his code so that it can be run as a
  scheduled job.
