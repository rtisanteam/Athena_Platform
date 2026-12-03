/*  60_measured_questions.sql  (Athena-CE, 1 Dec 2026)

    Rab, 1 Dec 2026, on Cyber Essentials Demo 3.3.a: "The expected answers should be a number. The categorisation for
    meets the target / close to the target / outside the target should be only visible to the admin". The measured
    questions (1.3, 2.3, 3.3.a, 4.1.b, 4.1.c, 4.4, 6.1) had their limits only in words, on each answer's description:
        "Target: at most 5 minutes; close: up to 15 minutes"        -> Meets "<= 5", Close "<= 15", Outside "otherwise"
        "Target: at least 12 characters; close: up to 8 characters" -> Meets ">= 12", Close ">= 8", Outside "otherwise"
    This writes each band's limit into the Options of its Number item (FIGURE), at every level (Store, Library and
    Workbook, so the demo workbooks answer by figure at once), in every schema. Workbook_Respond MEASURE (1.2) then takes
    the figure and works out the band; the portal asks for the figure only.
    Also: Workbook_Respond MEASURE for the portal (Write), in every schema. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Playbooks_AnswerData') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
;WITH b AS (
    SELECT d.Playbooks_AnswerDataID, a.AnswerFormal, d.Options,
           Dir   = CASE WHEN a.Description LIKE ''Target: at least %'' THEN ''>='' ELSE ''<='' END,
           Tgt   = TRY_CAST(LEFT(t.Rest, CHARINDEX('' '', t.Rest + '' '') - 1) AS decimal(19,4)),
           Near  = TRY_CAST(LEFT(SUBSTRING(a.Description, CHARINDEX(''up to '', a.Description) + 6, 50),
                             CHARINDEX('' '', SUBSTRING(a.Description, CHARINDEX(''up to '', a.Description) + 6, 50) + '' '') - 1) AS decimal(19,4))
    FROM   #S#.Playbooks_AnswerData d
    JOIN   #S#.Playbooks_Answers a ON a.Playbooks_AnswersID = d.Playbooks_AnswersID
    CROSS APPLY (SELECT Rest = REPLACE(REPLACE(a.Description, ''Target: at most '', ''''), ''Target: at least '', '''')) t
    WHERE  #S#.KWName(d.ResponseTypeID) = ''Number'' AND d.DataKey = ''FIGURE''
    AND    a.AnswerFormal IN (''Meets the target'', ''Close to the target'', ''Outside the target'')
    AND   (a.Description LIKE ''Target: at most %; close: up to %'' OR a.Description LIKE ''Target: at least %; close: up to %''))
UPDATE d SET Options = x.Band, Modified = GETDATE(), ModifiedBy = ''Setup''
FROM   #S#.Playbooks_AnswerData d
JOIN  (SELECT Playbooks_AnswerDataID,
              Band = CASE AnswerFormal WHEN ''Meets the target'' THEN CONCAT(Dir, '' '', FORMAT(Tgt, ''0.####''))
                                       WHEN ''Close to the target'' THEN CONCAT(Dir, '' '', FORMAT(Near, ''0.####''))
                                       ELSE ''otherwise'' END
       FROM b WHERE Tgt IS NOT NULL AND Near IS NOT NULL) x ON x.Playbooks_AnswerDataID = d.Playbooks_AnswerDataID
WHERE  ISNULL(d.Options, '''') <> x.Band;
PRINT CONCAT(''#S#: '', @@ROWCOUNT, '' band limits written'');
INSERT #S#.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
SELECT ''Workbook_Respond'', ''MEASURE'', ''Write'', ''Answer a question with a figure (the band is worked out from it)'', GETDATE(), ''System''
WHERE  NOT EXISTS (SELECT 1 FROM #S#.Security_Permissions WHERE ProcName = ''Workbook_Respond'' AND Command = ''MEASURE'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT lvl = ACE.KWName(p.LevelID), q.QuestionNumber, a.AnswerFormal, d.Options, n = COUNT(*)
FROM   ACE.Playbooks_AnswerData d JOIN ACE.Playbooks_Answers a ON a.Playbooks_AnswersID = d.Playbooks_AnswersID
JOIN   ACE.Playbooks_Questions q ON q.Playbooks_QuestionsID = a.Playbooks_QuestionsID JOIN ACE.Playbooks p ON p.PlaybooksID = q.PlaybooksID
WHERE  d.DataKey = 'FIGURE' AND ACE.KWName(p.LevelID) = 'Store'
GROUP  BY ACE.KWName(p.LevelID), q.QuestionNumber, a.AnswerOrder, a.AnswerFormal, d.Options ORDER BY q.QuestionNumber, a.AnswerOrder;
