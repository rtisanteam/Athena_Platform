/*  80_change_blockers_modules.sql  (QwikWins, 6 Dec 2026)

    Rab, 6 Dec 2026: "I wanted the playbooks to be in JE-Recovery Learning System as this org is about recovery process",
    and the module descriptions rewritten.
      1. The 15 Change Blockers module courses (made by 78: Library course + workbook each, StandardName Change Blockers)
         move from John Elford (QWSJEO) to the JE-Recovery Learning System (QWSJERLS): the playbooks, their own rows in
         the playbook tables, and their public page settings. Sessions are not touched (they belong to the person's
         organisation, and these courses have none). The Change Blockers diagnostic stays with John Elford.
      2. Each module's description, Rab's words, becomes its card (the public page and Courses and apps), and its first
         paragraph the playbook's summary (500 characters at most).
    Safe to run again: only what is still in John Elford moves; the descriptions are set each time.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @JEO nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJEO'),
        @RLS nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJERLS'),
        @n int, @sql nvarchar(max) = N'', @Now datetime = GETDATE(), @id nvarchar(20);
IF @JEO IS NULL OR @RLS IS NULL BEGIN RAISERROR('John Elford or the JE-Recovery Learning System was not found.', 16, 1); RETURN; END
DECLARE @P2 char(2) = CHAR(10) + CHAR(10);

-- Rab's descriptions (6 Dec 2026): what the blocker is, then what the module will help with
DECLARE @D TABLE (Name nvarchar(80) PRIMARY KEY, Body nvarchar(2000));
INSERT @D VALUES
(N'Low Emotional Capacity', CONCAT(N'When your emotional reserves are low, you may struggle to deal with additional demands, manage your emotions or engage with change, even when you recognise the benefits of doing so. You may appear unmotivated, resistant, indecisive, withdrawn or overly reactive, when in reality, you simply do not have the emotional capacity to deal with what is being asked of you.', @P2,
    N'This module will help you understand what affects your emotional capacity, learn how to monitor it and become more aware of the behaviours you default to when your emotional reserves are low. It will also help you develop practical ways to manage and protect your emotional capacity, making change more achievable.')),
(N'All-or-Nothing Thinking', CONCAT(N'When you engage in all-or-nothing thinking, you tend to view situations in extremes, with little room for anything in between. You may see things as either a success or a failure. If you cannot do something perfectly, completely or immediately, you may abandon it altogether. Even small setbacks can feel like total failure, making it difficult to maintain progress.', @P2,
    N'This module will help you understand what lies behind your all-or-nothing thinking, learn how to recognise it and become more aware of the behaviours you default to when thinking in extremes. It will also help you develop practical ways to think more flexibly, respond differently to setbacks and recognise that progress does not require perfection.')),
(N'Avoidance of Discomfort', CONCAT(N'When you experience discomfort, uncertainty or difficult emotions, or when something requires effort, you may find yourself avoiding these experiences, even when doing so creates longer-term problems. You may prioritise immediate relief over longer-term benefits, making it difficult to engage with the very things that could help you move forward.', @P2,
    N'This module will help you understand what lies behind your avoidance of discomfort, learn how to recognise it and become more aware of the behaviours you default to when faced with uncomfortable situations. It will also help you develop practical ways to manage discomfort, respond differently and recognise that feeling uncomfortable does not necessarily mean something is wrong.')),
(N'Lack of Structure', CONCAT(N'When you lack structure in your daily life, your good intentions may not be supported by the routines, plans or systems needed to turn them into action. You may find yourself relying on memory, motivation or chance rather than having a consistent structure in place. Even when you know what you need to do, a lack of structure can make it difficult to follow through and maintain progress.', @P2,
    N'This module will help you understand what lies behind your lack of structure, learn how to recognise it and become more aware of the behaviours you default to when structure is absent. It will also help you develop practical ways to build routines, organise your daily life and create a structure that supports lasting change.')),
(N'Emotional Reasoning', CONCAT(N'When you engage in emotional reasoning, you may treat your feelings as evidence of what is actually happening. If something feels difficult, risky or hopeless, you may assume that it is. Rather than examining the evidence or considering alternative explanations, you may allow your emotions to shape your understanding of a situation and influence how you respond.', @P2,
    N'This module will help you understand what lies behind your emotional reasoning, learn how to recognise it and become more aware of the behaviours you default to when your feelings influence your thinking. It will also help you develop practical ways to distinguish between feelings and facts, consider alternative perspectives and recognise that just because something feels true does not necessarily mean it is.')),
(N'Habit Loops and Automatic Behaviour', CONCAT(N'When you repeatedly engage in certain behaviours, they can become automatic, occurring with little conscious awareness. You may find yourself responding to familiar cues, situations or routines without stopping to consider what you are doing or why. Even when your intentions have changed, established habit loops can continue to influence your actions, making it difficult to break away from old patterns of behaviour.', @P2,
    N'This module will help you understand what lies behind your habit loops and automatic behaviours, learn how to recognise them and become more aware of the cues that trigger your default behaviours. It will also help you develop practical ways to interrupt existing habit loops, respond more consciously and establish new patterns of behaviour that support lasting change.')),
(N'Shame and Self-Judgement', CONCAT(N'When you experience shame and self-judgement, you may interpret your mistakes, setbacks or struggles as evidence of personal flaws. Rather than recognising that making mistakes is a natural part of learning and change, you may become overly critical of yourself. This can reduce your confidence, undermine your belief in your ability to change and make it more difficult to re-engage when things go wrong.', @P2,
    N'This module will help you understand what lies behind your shame and self-judgement, learn how to recognise them and become more aware of the behaviours you default to when judging yourself negatively. It will also help you develop practical ways to respond to setbacks with greater understanding, challenge your self-critical thinking and recognise that making a mistake does not make you a failure.')),
(N'Unrealistic Expectations', CONCAT(N'When you set unrealistic expectations, you may establish goals, timelines or standards that are beyond what you can realistically achieve or sustain. You may expect too much of yourself, underestimate the time and effort needed to change or overlook the progress you are already making. When you fall short of these expectations, you may experience frustration, disappointment or a loss of confidence, making it more difficult to remain engaged.', @P2,
    N'This module will help you understand what lies behind your unrealistic expectations, learn how to recognise them and become more aware of the behaviours you default to when your expectations are not met. It will also help you develop practical ways to set realistic goals, adjust your expectations and recognise that meaningful change takes time, effort and consistent practice.')),
(N'Environmental Triggers', CONCAT(N'When you encounter certain people, places, situations, routines or sensory cues, they may automatically trigger unhelpful thoughts, emotions or behaviours. You may find yourself unintentionally repeating old patterns because something in your environment activates a familiar response before you have consciously considered how to respond. Even when your intentions have changed, your surroundings can continue to influence your behaviour.', @P2,
    N'This module will help you understand what lies behind your environmental triggers, learn how to recognise them and become more aware of the behaviours you default to when exposed to them. It will also help you develop practical ways to manage your environment, interrupt automatic responses and make more conscious decisions that support lasting change.')),
(N'Lack of Meaning or Purpose', CONCAT(N'When you lack a sense of meaning or purpose, you may struggle to connect your actions, goals or efforts to change with something that is personally meaningful to you. Without a clear sense of purpose, your motivation may become inconsistent, and positive actions may feel more like obligations than choices that reflect your personal values.', @P2,
    N'This module will help you understand what lies behind your lack of meaning or purpose and become more aware of the behaviours you default to when you lack direction. It will also help you develop practical ways to identify what matters to you and connect your daily actions to a greater sense of purpose.')),
(N'Social Disconnection', CONCAT(N'When you feel isolated, unsupported or disconnected from meaningful relationships, you may find it more difficult to sustain change. Without a sense of belonging or trusted connections, you may withdraw from others, avoid seeking help or underestimate the positive influence that social support can have on your progress.', @P2,
    N'This module will help you understand what lies behind your social disconnection, learn how to recognise it and become more aware of the behaviours you default to when you feel disconnected. It will also help you develop practical ways to build meaningful relationships, reach out for support and strengthen your sense of belonging.')),
(N'Decision Fatigue', CONCAT(N'When you become mentally exhausted from making frequent decisions or managing competing demands, your ability to make thoughtful decisions may decline. You may find yourself delaying, avoiding, rushing or leaving decisions to others. Even simple choices can begin to feel overwhelming, making it more difficult to maintain progress.', @P2,
    N'This module will help you understand what lies behind your decision fatigue, learn how to recognise it and become more aware of the behaviours you default to when your mental energy is low. It will also help you develop practical ways to reduce unnecessary demands, simplify decision-making and manage your mental energy more effectively.')),
(N'Waiting for Motivation', CONCAT(N'When you believe you need to feel motivated before taking action, you may find yourself delaying progress while waiting for the right mood, inspiration or a boost of energy. Your actions become dependent on how you feel rather than being guided by your commitments, habits or personal values.', @P2,
    N'This module will help you understand what lies behind your tendency to wait for motivation and become more aware of the behaviours you default to when motivation is low. It will also help you develop practical ways to take action regardless of how motivated you feel and recognise that motivation often follows action rather than precedes it.')),
(N'Fear of Change', CONCAT(N'When you perceive change as threatening, uncertain or risky, you may find yourself hesitating, avoiding or resisting it. Even when you recognise the potential benefits of change, concerns about loss, discomfort, failure or the unknown may prevent you from moving forward. Familiar situations can often feel safer, even when they are not beneficial to you.', @P2,
    N'This module will help you understand what lies behind your fear of change, learn how to recognise it and become more aware of the behaviours you default to when faced with uncertainty. It will also help you develop practical ways to manage your fears, build confidence and approach change differently.')),
(N'Inconsistent Effort', CONCAT(N'When you struggle with inconsistent effort, you may start with good intentions but find it difficult to sustain your efforts over time. Your progress may occur in bursts, driven by enthusiasm, urgency or external pressure rather than consistent habits. This can lead to cycles of strong engagement followed by periods of inactivity, making lasting change more difficult.', @P2,
    N'This module will help you understand what lies behind your inconsistent effort, learn how to recognise it and become more aware of the behaviours you default to when your enthusiasm declines. It will also help you develop practical ways to build consistent habits, maintain steady effort and sustain progress over time.'));

-- the modules: the Change Blockers courses (Library and workbooks), wherever they are now
DECLARE @M TABLE (PlaybooksID nvarchar(20) PRIMARY KEY, Name nvarchar(80), InJEO bit);
INSERT @M SELECT p.PlaybooksID, p.ShortName, CASE WHEN p.OrganisationsID = @JEO THEN 1 ELSE 0 END
FROM   QWS.Playbooks p JOIN @D d ON d.Name = p.ShortName
WHERE  p.OrganisationsID IN (@JEO, @RLS) AND p.StandardName = 'Change Blockers' AND p.PlaybookKind = 'Course';
SELECT @n = COUNT(*) FROM @M;
IF @n <> 30 BEGIN RAISERROR('Expected 30 module playbooks (15 Library courses and 15 workbooks), found %d: nothing changed.', 16, 1, @n); RETURN; END

BEGIN TRAN;
-- 1. the move: every playbook table that holds a row of one of them (not sessions: they are the person's)
SELECT @sql += N'UPDATE QWS.' + QUOTENAME(t.name) + N' SET OrganisationsID = @RLS WHERE OrganisationsID = @JEO AND PlaybooksID IN (SELECT PlaybooksID FROM #M WHERE InJEO = 1);' + CHAR(10)
FROM   sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE  s.name = 'QWS' AND t.name NOT LIKE 'Transactions[_]%' AND t.name <> 'Workbook_Sessions'
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'PlaybooksID')
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'OrganisationsID');
SELECT * INTO #M FROM @M;
EXEC sp_executesql @sql, N'@JEO nvarchar(20), @RLS nvarchar(20)', @JEO, @RLS;
UPDATE p SET PublisherOrganisationsID = @RLS, Modified = @Now, ModifiedBy = 'Setup'
FROM   QWS.Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID WHERE p.PublisherOrganisationsID = @JEO;

-- 2. the descriptions: the card on the page and under Courses and apps (the whole text); the playbook's summary (500
--    characters: the first paragraph, what the blocker is); "More about it" (Description) cleared: it held the
--    practitioner guidance copied from the diagnostic by 78, which is still on the diagnostic's dimensions
UPDATE p SET Summary = LEFT(LEFT(d.Body, CHARINDEX(@P2, d.Body + @P2) - 1), 500), Description = NULL, Modified = @Now, ModifiedBy = 'Setup'
FROM   QWS.Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID JOIN @D d ON d.Name = m.Name;
UPDATE w SET CardSummary = d.Body, Modified = @Now, ModifiedBy = 'Setup'
FROM   QWS.Public_Workbooks w JOIN #M m ON m.PlaybooksID = w.PlaybooksID JOIN @D d ON d.Name = m.Name;

-- the notes history of each
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT PlaybooksID FROM #M;
OPEN c; FETCH c INTO @id;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC QWS.Notes_Log 'Playbooks', @id, N'Moved to the JE-Recovery Learning System (if it was with John Elford); description updated (Rab, 6 Dec 2026).', NULL, 'Setup';
    FETCH c INTO @id;
END
CLOSE c; DEALLOCATE c;
COMMIT;

SELECT CONCAT(o.oLoginCode, '|', QWS.KWName(p.LevelID), '|', COUNT(*), '|', SUM(CASE WHEN LEFT(p.Summary, 9) = N'When you ' OR LEFT(p.Summary, 9) = N'When your' THEN 1 ELSE 0 END), ' with the new words')
FROM   QWS.Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID JOIN QWS.Organisations o ON o.OrganisationsID = p.OrganisationsID
GROUP  BY o.oLoginCode, p.LevelID;
SELECT CONCAT('CARDS|', COUNT(*), '|', o.oLoginCode) FROM QWS.Public_Workbooks w JOIN #M m ON m.PlaybooksID = w.PlaybooksID
JOIN QWS.Organisations o ON o.OrganisationsID = w.OrganisationsID GROUP BY o.oLoginCode;
