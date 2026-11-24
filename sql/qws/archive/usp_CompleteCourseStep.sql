-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

CREATE   PROCEDURE [QWS].[usp_CompleteCourseStep]
    @CourseEnrolmentID bigint,
    @CourseStepID bigint,
    @ScorePercentage decimal(7,4)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    MERGE [QWS].[CourseStepProgress] AS t
    USING (SELECT @CourseEnrolmentID e,@CourseStepID s) AS x
       ON t.CourseEnrolmentID=x.e AND t.CourseStepID=x.s
    WHEN MATCHED THEN UPDATE SET ProgressStatus='Completed',ScorePercentage=@ScorePercentage,CompletedAt=SYSUTCDATETIME(),StartedAt=COALESCE(t.StartedAt,SYSUTCDATETIME())
    WHEN NOT MATCHED THEN INSERT(CourseEnrolmentID,CourseStepID,ProgressStatus,ScorePercentage,StartedAt,CompletedAt)
         VALUES(@CourseEnrolmentID,@CourseStepID,'Completed',@ScorePercentage,SYSUTCDATETIME(),SYSUTCDATETIME());
END;
