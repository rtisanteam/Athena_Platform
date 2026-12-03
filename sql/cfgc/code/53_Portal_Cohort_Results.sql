-- Code: View  Portal_Cohort_Results  v1.0  Everyone's results for a workbook, per dimension and band: the group summary's figures
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Cohort_Results AS
-- QwikWins stage 4: each person's LATEST submitted session of a workbook (a retake replaces their earlier one), among
-- the sessions the signed-in person may see (Portal_Sessions: an administrator, everyone in the organisation and below).
-- One row per workbook, dimension and band: BandPeople have that band; People, AvgScore, LowScore, HighScore are the
-- dimension's over everyone; BandAvg (the band's average score) orders the bands from low to high.
WITH latest AS (
    SELECT s.Workbook_SessionsID, s.PlaybooksID,
           Seq = ROW_NUMBER() OVER (PARTITION BY s.PlaybooksID, COALESCE(s.UsersID, s.GuestEmail) ORDER BY s.SubmittedDate DESC, s.Attempt DESC)
    FROM   {[SchemaName]}.Portal_Sessions s
    WHERE  s.SessionStatus IN ('Submitted', 'Complete')
), r AS (
    SELECT l.PlaybooksID, x.DimensionKey, x.Name, x.ShortName, x.DimensionSet, x.DisplayOrder, x.MaxScore, x.Score, x.Band
    FROM   latest l JOIN {[SchemaName]}.Portal_Session_Results x ON x.Workbook_SessionsID = l.Workbook_SessionsID
    WHERE  l.Seq = 1
)
SELECT PlaybooksID, DimensionKey, Name, ShortName, DimensionSet, DisplayOrder, MaxScore, Band,
       BandPeople = COUNT(*),
       BandAvg    = CAST(AVG(Score) AS decimal(9,2)),
       People     = SUM(COUNT(*)) OVER (PARTITION BY PlaybooksID, DimensionKey),
       AvgScore   = CAST(SUM(SUM(Score)) OVER (PARTITION BY PlaybooksID, DimensionKey) / NULLIF(SUM(COUNT(Score)) OVER (PARTITION BY PlaybooksID, DimensionKey), 0) AS decimal(9,2)),
       LowScore   = MIN(MIN(Score)) OVER (PARTITION BY PlaybooksID, DimensionKey),
       HighScore  = MAX(MAX(Score)) OVER (PARTITION BY PlaybooksID, DimensionKey)
FROM   r
GROUP  BY PlaybooksID, DimensionKey, Name, ShortName, DimensionSet, DisplayOrder, MaxScore, Band;
