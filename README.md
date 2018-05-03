InstantSummaryOfAchievement
===========================

Maintainer: Nicole Klir <Klir.N@cambridgeassessment.org.uk>

# About

The Instant Summary of Achievement (ISAWG) measure is a single
measure, summarising a candidates achievement in all the exams they
have taken with either OCR or CIE within a given session.

ISAWG uses Principal Components Analysis (PCA) calculated using the
'alternating regression' approach to provide an estimate of the
overall ability of each candidate. It is based upon candidates raw
scores and as such has the potential to be used in awarding.

Further information is available in Tom Benton's 2015 research project
report (Y:\RD\Internal\Final
Reports\2015\TCB_5.10_GradeFreeSummariesOfAchievementv2.pdf)


# Input

- Run the Setup script `Sessions_GenerateIncludedList` to run for a particular session over the required time frame.
- The ISAWG is an overnight scheduled job.
- The ISAWG is based on the available marks for a particular candidate
  and as such updates every time new marks are received.

# Output

Creates a table `ISAWG` in `ISPWarehouse_Research` with the following columns:

- *LinkSet* The set used to calculate the ISAWG
- *ISAWG* Candidates score calculated from all components
- *EISAWG* Candidates score calculated from all components except the
  one of interest
- *Alpha* PCA coefficient for the component
- *Beta* PCA coefficient for the component
- *ncomps* Number of components included in the ISAWG calculation
- *UsedMarks* Marks used in the calculation (Note: these are
  standardised within the analysis by transforming the marks on each
  assessment to have a mean of zero and a standard deviation of one
  amongst the candidates that took the assessment)



# Contents

- `code` contains the a series of SAS files. These coontain the code for the ISAWG master program and the macros required by the deployed SAS service.
- `setup` contains a SAS script used to configure the service
- `utilities` contains miscellaneous scripts related to ISAWG.  Includes some
  tests to ensure that ISAWG is being calculated correctly and a macro
  to calculate a custom externalised ISAWG.
- The main folder contains CHANGELOG and README files, as well as a Python script which can be used to delpoy the service to either of the DEV, UAT or PRD servers.
