-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

CREATE   PROCEDURE [QWS].[usp_CompleteFormSession]
    @FormSessionID bigint
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRAN;
    DECLARE @Raw decimal(14,4),@Max decimal(14,4);
    SELECT @Raw=SUM(ISNULL(sa.AwardedScore,0))
    FROM [QWS].[SessionQuestions] sq LEFT JOIN [QWS].[SessionAnswers] sa ON sa.SessionQuestionID=sq.SessionQuestionID
    WHERE sq.FormSessionID=@FormSessionID;
    SELECT @Max=SUM(ISNULL(x.MaxScore,0))
    FROM [QWS].[SessionQuestions] sq
    OUTER APPLY(SELECT MAX(BaseScore) MaxScore FROM [QWS].[AnswerOptions] ao WHERE ao.QuestionID=sq.QuestionID) x
    WHERE sq.FormSessionID=@FormSessionID;
    UPDATE [QWS].[FormSessions]
       SET SessionStatus='Completed',CompletedAt=SYSUTCDATETIME(),TotalRawScore=@Raw,
           TotalPercentage=CASE WHEN ISNULL(@Max,0)=0 THEN NULL ELSE 100.0*@Raw/@Max END
     WHERE FormSessionID=@FormSessionID;
    DELETE FROM [QWS].[SessionMetricResults] WHERE FormSessionID=@FormSessionID;
    INSERT [QWS].[SessionMetricResults](FormSessionID,MetricID,RawScore,PercentageScore,BandCode,NarrativeText)
    SELECT @FormSessionID,qmm.MetricID,
           SUM(ISNULL(sa.AwardedScore,0)*(qmm.WeightPercentage/100.0)),
           CASE WHEN SUM(ISNULL(mx.MaxScore,0)*(qmm.WeightPercentage/100.0))=0 THEN NULL
                ELSE 100.0*SUM(ISNULL(sa.AwardedScore,0)*(qmm.WeightPercentage/100.0))/SUM(ISNULL(mx.MaxScore,0)*(qmm.WeightPercentage/100.0)) END,
           CASE WHEN 100.0*SUM(ISNULL(sa.AwardedScore,0)*(qmm.WeightPercentage/100.0))/NULLIF(SUM(ISNULL(mx.MaxScore,0)*(qmm.WeightPercentage/100.0)),0)<50 THEN 'Emerging'
                WHEN 100.0*SUM(ISNULL(sa.AwardedScore,0)*(qmm.WeightPercentage/100.0))/NULLIF(SUM(ISNULL(mx.MaxScore,0)*(qmm.WeightPercentage/100.0)),0)<80 THEN 'Building'
                ELSE 'Thriving' END,
           NULL
    FROM [QWS].[SessionQuestions] sq
    JOIN [QWS].[QuestionMetricMappings] qmm ON qmm.QuestionID=sq.QuestionID
    LEFT JOIN [QWS].[SessionAnswers] sa ON sa.SessionQuestionID=sq.SessionQuestionID
    OUTER APPLY(SELECT MAX(BaseScore) MaxScore FROM [QWS].[AnswerOptions] ao WHERE ao.QuestionID=sq.QuestionID) mx
    WHERE sq.FormSessionID=@FormSessionID
    GROUP BY qmm.MetricID;
    COMMIT;
END;
