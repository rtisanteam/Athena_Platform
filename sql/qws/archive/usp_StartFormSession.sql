-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

CREATE   PROCEDURE [QWS].[usp_StartFormSession]
    @FormVersionID bigint,
    @UserID bigint,
    @CourseEnrolmentID bigint = NULL,
    @FormSessionID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRAN;
    IF NOT EXISTS (SELECT 1 FROM [QWS].[FormVersions] WHERE FormVersionID=@FormVersionID AND StatusCode IN ('Published','Superseded'))
        THROW 51103, 'Only a published form version can be started.', 1;
    INSERT [QWS].[FormSessions](FormVersionID,UserID,CourseEnrolmentID)
    VALUES(@FormVersionID,@UserID,@CourseEnrolmentID);
    SET @FormSessionID=SCOPE_IDENTITY();
    UPDATE [QWS].[FormVersions] SET FirstUsedAt=COALESCE(FirstUsedAt,SYSUTCDATETIME()) WHERE FormVersionID=@FormVersionID;
    ;WITH Picked AS
    (
      SELECT qg.QuestionGroupID,q.QuestionID,qg.SequenceNumber,
             ROW_NUMBER() OVER(PARTITION BY qg.QuestionGroupID ORDER BY NEWID()) AS rn,
             qg.SelectionMode,qg.QuestionsToPresent
      FROM [QWS].[FormSections] fs
      JOIN [QWS].[QuestionGroups] qg ON qg.FormSectionID=fs.FormSectionID
      JOIN [QWS].[Questions] q ON q.QuestionGroupID=qg.QuestionGroupID AND q.IsActive=1
      WHERE fs.FormVersionID=@FormVersionID
    )
    INSERT [QWS].[SessionQuestions](FormSessionID,QuestionGroupID,QuestionID,DisplaySequence)
    SELECT @FormSessionID,QuestionGroupID,QuestionID,
           ROW_NUMBER() OVER(ORDER BY SequenceNumber,QuestionGroupID,QuestionID)
    FROM Picked
    WHERE SelectionMode='All'
       OR (SelectionMode IN ('RandomOne','Rotate') AND rn=1)
       OR (SelectionMode='RandomN' AND rn<=QuestionsToPresent);
    COMMIT;
    SELECT @FormSessionID AS FormSessionID;
END;
