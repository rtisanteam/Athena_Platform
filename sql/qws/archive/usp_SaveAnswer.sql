-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

CREATE   PROCEDURE [QWS].[usp_SaveAnswer]
    @SessionQuestionID bigint,
    @AnswerOptionID bigint = NULL,
    @RankPosition int = NULL,
    @NumericValue decimal(14,4) = NULL,
    @TextValue nvarchar(max) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Score decimal(14,4), @Method varchar(30), @QuestionID bigint;
    SELECT @QuestionID=sq.QuestionID,@Method=q.ScoringMethod
    FROM [QWS].[SessionQuestions] sq JOIN [QWS].[Questions] q ON q.QuestionID=sq.QuestionID
    WHERE sq.SessionQuestionID=@SessionQuestionID;
    IF @QuestionID IS NULL THROW 51104, 'Session question not found.', 1;
    IF @AnswerOptionID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM [QWS].[AnswerOptions] WHERE AnswerOptionID=@AnswerOptionID AND QuestionID=@QuestionID)
        THROW 51105, 'The answer does not belong to the presented question.', 1;
    SELECT @Score=ao.BaseScore FROM [QWS].[AnswerOptions] ao WHERE ao.AnswerOptionID=@AnswerOptionID;
    IF @Method='PositionWeighted'
      SELECT @Score=@Score*(pw.WeightPercentage/100.0) FROM [QWS].[PositionWeights] pw WHERE pw.QuestionID=@QuestionID AND pw.PositionNumber=@RankPosition;
    IF @Method IN ('Scale','Number') SET @Score=@NumericValue;
    INSERT [QWS].[SessionAnswers](SessionQuestionID,AnswerOptionID,RankPosition,NumericValue,TextValue,AwardedScore)
    VALUES(@SessionQuestionID,@AnswerOptionID,@RankPosition,@NumericValue,@TextValue,@Score);
END;
