/*  05_QWS_seed_tea.sql  (QwikWins demo content: the tea diagnostic, the tea course and the brew planner)

    The content in docs/qwikwins-tea-course.md, written in QwikWins Public Share's Library, then submitted to the Store and
    approved by QWS_Admin, and downloaded:
      QwikWins Public Community   all three (Tea know-how diagnostic, Making the perfect cup of tea, Brew planner)
      Acme Cafes Ltd  the course and the brew planner (the diagnostic comes with the course)
    The kind of content (Diagnostic / Course / App) is held in StandardName for now; a proper content-type column comes
    with the QwikWins engine additions (show-when, tool and content steps, assigned workbooks, workbook links).
    Answer scores are 0-100 (the documented 10 / 6 / 3 / 0 scale times ten). Safe to run again: skipped if the
    Library already has the content.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = QWS.GETOrganisationID('GETID', '/QwikWins Public Share'), @Active nvarchar(20) = QWS.KW('RecordState', 'Active'),
        @Lib nvarchar(20) = QWS.KW('PlaybookLevel', 'Library'), @Now datetime = GETDATE(), @By varchar(60) = 'Setup';
IF @Org IS NULL BEGIN RAISERROR('QwikWins Public Share not found - run 04_QWS_demo_organisations.sql first.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM QWS.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = N'Tea know-how diagnostic')
BEGIN PRINT 'The tea content is already in QwikWins Public Share''s Library.'; RETURN; END

---------------------------------------------------------------------------------------------- the three playbooks
DECLARE @PB TABLE (PB varchar(10), Name nvarchar(80), Kind varchar(20), Descr nvarchar(1000), Summ nvarchar(400));
INSERT @PB VALUES
('DIAG', N'Tea know-how diagnostic', 'Diagnostic',
 N'Ten "what would you do" questions that find your level in making tea: water, temperature, timing, milk and extras, fruit and herbal infusions, iced tea and storage. Returns a score, a level (Beginner, Intermediate, Advanced) and your weak areas. About 5 minutes.',
 N'Find your tea-making level in 5 minutes.'),
('COURSE', N'Making the perfect cup of tea', 'Course',
 N'A course that starts where you are: the tea diagnostic sets your level, you see the content for that level, then a scenario check moves you on or sends you back for another go. Includes one diagnostic run and 12 months of the Brew planner.',
 N'From a proper mug of builder''s tea to cold brew and iced fruit tea.'),
('APP', N'Brew planner', 'App',
 N'Tell it the tea, hot or iced, mug or pot, how many cups and whether you take milk: it gives the water temperature, steep time, method and how much tea to use. Every plan is kept, so you build a history of your brews.',
 N'The right temperature, time and method for any tea.');

---------------------------------------------------------------------------------------------- questions
DECLARE @Q TABLE (PB varchar(10), K varchar(40), Sec nvarchar(100), Ord int, Num varchar(20), Title nvarchar(200), Plain nvarchar(1000),
                  Guidance nvarchar(2000), Teaches nvarchar(1000), Why nvarchar(1000));
INSERT @Q VALUES
-- the diagnostic (area in brackets)
('DIAG','TEA:D1','Water',10,'D1','Water','You''re about to make a pot of tea. The kettle still has water in it from this morning. What do you do?','Area: Water',NULL,NULL),
('DIAG','TEA:D2','Temperature',20,'D2','Black tea temperature','What water do you want for a strong black tea, such as English Breakfast?','Area: Temperature',NULL,NULL),
('DIAG','TEA:D3','Temperature',30,'D3','Green tea','A friend gives you good green tea. How do you brew it?','Area: Temperature',NULL,NULL),
('DIAG','TEA:D4','Timing',40,'D4','Steeping a teabag','You''re making a mug of black tea with a teabag. How long do you leave it?','Area: Timing',NULL,NULL),
('DIAG','TEA:D5','Milk and extras',50,'D5','Milk in a mug','You''re making tea in a mug with a teabag. When does the milk go in?','Area: Milk and extras',NULL,NULL),
('DIAG','TEA:D6','Milk and extras',60,'D6','Lemon','Someone asks for lemon in their black tea. What else do you check?','Area: Milk and extras',NULL,NULL),
('DIAG','TEA:D7','Fruit and herbal',70,'D7','Fruit tea','How do you make a fruit or herbal infusion?','Area: Fruit and herbal',NULL,
 'Fruit and herbal infusions are plant material that hasn''t been treated, so they are made with freshly boiled water. Products sold for cold infusion are prepared for it; ordinary ones aren''t.'),
('DIAG','TEA:D8','Fruit and herbal',80,'D8','Milk in fruit tea','A child wants milk in their strawberry fruit tea. What do you say?','Area: Fruit and herbal',NULL,NULL),
('DIAG','TEA:D9','Iced',90,'D9','Quick iced tea','It''s hot, and you want iced black tea in 10 minutes. What''s the best way?','Area: Iced',NULL,NULL),
('DIAG','TEA:D10','Storage',100,'D10','Storage','Where do you keep loose tea?','Area: Storage',NULL,NULL),
-- the course
('COURSE','TEA:C1.1','1 Know your level',10,'1.1','Tea know-how diagnostic','Take the tea diagnostic, so the course starts at your level.',
 'Tool step: runs the Tea know-how diagnostic (FOCUS = All) and brings back SCORE, LEVEL and WEAK_AREAS. A result from the last 30 days can be reused if you choose.',
 'Finds where you are, so you don''t sit through what you already know.',NULL),
('COURSE','TEA:C1.2','1 Know your level',20,'1.2','Your level','Here is your level and what we''ll cover.',
 'Shows the level from the diagnostic and lists your weak areas.',NULL,NULL),
('COURSE','TEA:C2.1','2 Brewing well',110,'2.1','Beginner: a proper mug of black tea','Watch the Beginner lesson.',
 'Show when: level is Beginner, or the section is being repeated. Slides 1-7, video 0-7 min (placeholders until Joe''s material exists).',
 'Fresh water, a full boil, 3-5 minutes, bag out, then milk; don''t squeeze the bag.',NULL),
('COURSE','TEA:C2.2','2 Brewing well',120,'2.2','Intermediate: green, herbal and fruit','Watch the Intermediate lesson.',
 'Show when: level is Intermediate. Slides 8-10, video 8-12 min (placeholders).',
 'Temperature by tea type, why fruit infusions need boiling water, milk and lemon don''t mix.',NULL),
('COURSE','TEA:C2.3','2 Brewing well',130,'2.3','Advanced: iced and cold brew','Watch the Advanced lesson.',
 'Show when: level is Advanced. Slides 11-19, video 13-20 min (placeholders).',
 'Flash chilling, cold brew in the fridge, iced fruit tea done safely, batch brewing.',NULL),
('COURSE','TEA:C2.4','2 Brewing well',140,'2.4','Extra help for your weak areas','Watch the short clips for the areas the diagnostic flagged.',
 'Show when: WEAK_AREAS includes an area not covered at your level. One short clip per area (e.g. Storage in 2 minutes).',NULL,NULL),
('COURSE','TEA:S1','2 Scenario check',210,'S1','A strong tea, fast','Your friend''s kettle was boiled 20 minutes ago. They want a strong builder''s tea, fast.','Pass mark for the check: 70%.',NULL,NULL),
('COURSE','TEA:S2','2 Scenario check',220,'S2','Iced fruit tea for a guest','A guest asks for iced fruit tea on a hot day, with an ordinary fruit tea (not a cold-infusion one).',NULL,NULL,
 'Ordinary fruit infusions are made with freshly boiled water, then cooled quickly: never cold-steeped unless the pack says so.'),
('COURSE','TEA:S3','2 Scenario check',230,'S3','Bitter green tea','Someone wants green tea but says it always tastes bitter.',NULL,NULL,NULL),
('COURSE','TEA:S4','2 Scenario check',240,'S4','A pot for four','You''re making a pot for four people: two take milk, one takes lemon, one takes it black.',NULL,NULL,NULL),
('COURSE','TEA:S5','2 Scenario check',250,'S5','Iced tea for a party','You want a big jug of iced black tea for a party tomorrow.',NULL,NULL,NULL),
('COURSE','TEA:C3.1','3 Tea for a crowd',310,'3.1','Tea for a crowd (outline)','Batch brewing, keeping tea hot or cold for an hour, and timing a round for 10 people.',
 'Show when: the Section 2 scenario check is passed (70% or more). Outline only: has its own short scenario check.',NULL,NULL),
('COURSE','TEA:C4.1','4 Finish',410,'4.1','Your Brew planner','The Brew planner is now in My tools for 12 months.',NULL,NULL,NULL),
-- the app
('APP','TEA:A1','Plan a brew',10,'1','Plan a brew','What are you making?',
 'Gives back: water temperature, steep time, method (for iced: flash chill or cold brew, with the safe method for fruit infusions), tea quantity for the number of cups, and "milk: yes or no" with a warning if lemon is also chosen.',NULL,NULL);

---------------------------------------------------------------------------------------------- answers (scores 0-100)
DECLARE @A TABLE (QK varchar(40), AK varchar(40), Ord int, Plain nvarchar(400), Score decimal(8,2));
INSERT @A VALUES
('TEA:D1','A',10,'Empty it and boil fresh cold water',100),('TEA:D1','B',20,'Top it up with fresh water and boil',60),
('TEA:D1','C',30,'Boil what''s there; water is water',30),('TEA:D1','D',40,'Use hot water from the tap to save time',0),
('TEA:D2','A',10,'Freshly boiled, used straight away',100),('TEA:D2','B',20,'Boiled and left for 5 minutes',60),
('TEA:D2','C',30,'Hand-hot',30),('TEA:D2','D',40,'It doesn''t matter',0),
('TEA:D3','A',10,'Water off the boil, about 70-80°C, for 2-3 minutes',100),('TEA:D3','B',20,'Boiling water, but only for 1 minute',60),
('TEA:D3','C',30,'Boiling water for 4-5 minutes, like black tea',30),('TEA:D3','D',40,'Cold water, straight from the tap',0),
('TEA:D4','A',10,'3-5 minutes, depending on how strong you like it',100),('TEA:D4','B',20,'About 1 minute, then squeeze the bag to make it stronger',30),
('TEA:D4','C',30,'Until the tea is cool enough to drink',30),('TEA:D4','D',40,'Dip it in and out a couple of times',0),
('TEA:D5','A',10,'After the tea has steeped and the bag is out',100),('TEA:D5','B',20,'Halfway through steeping',30),
('TEA:D5','C',30,'Before the water, so it doesn''t scald',30),('TEA:D5','D',40,'Milk goes in with the bag and boiling water',0),
('TEA:D6','A',10,'That they don''t also want milk: lemon makes milk curdle',100),('TEA:D6','B',20,'Whether they want sugar too',60),
('TEA:D6','C',30,'Add the lemon before the water so it infuses',30),('TEA:D6','D',40,'Nothing: add lemon and milk as usual',0),
('TEA:D7','A',10,'Freshly boiled water, steep 5-8 minutes',100),('TEA:D7','B',20,'Freshly boiled water, steep 1-2 minutes',60),
('TEA:D7','C',30,'Water off the boil, as for green tea',30),('TEA:D7','D',40,'Cold water, left in the fridge, unless the pack says it''s made for cold infusing',0),
('TEA:D8','A',10,'Fruit teas are usually acidic, so milk may curdle; try it without, or a little honey',100),('TEA:D8','B',20,'Add milk first, then the tea',30),
('TEA:D8','C',30,'Use cream instead',30),('TEA:D8','D',40,'Fine, add plenty of milk',0),
('TEA:D9','A',10,'Brew it double strength with hot water, then pour it over lots of ice',100),('TEA:D9','B',20,'Brew normally and add 2 ice cubes',60),
('TEA:D9','C',30,'Brew it normally and put it in the fridge',30),('TEA:D9','D',40,'Put teabags in cold water for 10 minutes',30),
('TEA:D10','A',10,'In an airtight tin, away from light, heat and strong smells',100),('TEA:D10','B',20,'In its paper bag in a cupboard',60),
('TEA:D10','C',30,'In a glass jar on a sunny windowsill, so you can see it',30),('TEA:D10','D',40,'In the fridge, open, next to the onions',0),
('TEA:C1.1','DONE',10,'Diagnostic completed',NULL),('TEA:C1.1','REUSE',20,'Used my recent result',NULL),
('TEA:C1.2','SEEN',10,'Seen',NULL),
('TEA:C2.1','WATCHED',10,'Watched',NULL),('TEA:C2.2','WATCHED',10,'Watched',NULL),('TEA:C2.3','WATCHED',10,'Watched',NULL),('TEA:C2.4','WATCHED',10,'Watched',NULL),
('TEA:S1','A',10,'Re-boil the kettle, then brew 4-5 minutes, bag out, then milk',100),('TEA:S1','B',20,'Microwave a mug of the warm water',30),
('TEA:S1','C',30,'Use the warm water and leave the bag in longer',30),('TEA:S1','D',40,'Use the warm water and squeeze the bag hard',0),
('TEA:S2','A',10,'Brew with freshly boiled water, steep 5-8 minutes, cool quickly over plenty of ice, then fridge',100),
('TEA:S2','B',20,'Brew with freshly boiled water and leave it on the side to cool for a few hours',30),
('TEA:S2','C',30,'Make it with water off the boil to save cooling time',30),('TEA:S2','D',40,'Put the bags in cold water in the fridge overnight',0),
('TEA:S3','A',10,'Let the water cool to about 70-80°C and steep for 2-3 minutes',100),('TEA:S3','B',20,'Use more tea for a shorter time with boiling water',60),
('TEA:S3','C',30,'Add sugar to hide the bitterness',30),('TEA:S3','D',40,'Steep it longer so the bitterness "settles"',0),
('TEA:S4','A',10,'Brew the pot, pour, then add milk or a lemon slice to each cup, never both',100),('TEA:S4','B',20,'Brew it stronger and let people add water',60),
('TEA:S4','C',30,'Make the lemon one in a separate mug with milk',30),('TEA:S4','D',40,'Add milk to the pot so it''s ready for everyone',0),
('TEA:S5','A',10,'Cold brew it: teabags in cold water in the fridge overnight, then strain; keep it chilled',100),('TEA:S5','B',20,'Brew it hot tomorrow and add a few ice cubes',60),
('TEA:S5','C',30,'Brew it hot tonight and leave it on the side until the party',30),('TEA:S5','D',40,'Steep teabags in warm water on the side overnight',0),
('TEA:C3.1','DONE',10,'Completed',NULL),
('TEA:C4.1','SEEN',10,'Seen',NULL),
('TEA:A1','PLAN',10,'Plan it',NULL);

---------------------------------------------------------------------------------------------- what an answer asks for next
DECLARE @D TABLE (QK varchar(40), AK varchar(40), DK varchar(40), Ord int, Prompt nvarchar(500), Name nvarchar(100), Type varchar(20), Req bit, Help nvarchar(1000), Opts nvarchar(1000));
INSERT @D VALUES
('TEA:C1.1','DONE','DIAG_LEVEL',10,'Your level (from the diagnostic)','Level','Choice',1,'Filled in from the diagnostic''s LEVEL output once tool steps are built.','Beginner|Intermediate|Advanced'),
('TEA:C1.1','DONE','DIAG_SCORE',20,'Your score (from the diagnostic)','Score','Number',1,'0-100, from the diagnostic''s SCORE output.',NULL),
('TEA:C1.1','DONE','DIAG_WEAK',30,'Your weak areas (from the diagnostic)','Weak areas','Text',0,'From the diagnostic''s WEAK_AREAS output.',NULL),
('TEA:C1.1','REUSE','DIAG_REUSED',10,'Date of the result you reused','Result date','Date',1,'Results from the last 30 days can be reused.',NULL),
('TEA:C2.1','WATCHED','LESSON_BEG',10,'Beginner lesson','Lesson','Link',0,'Slides 1-7, video 0-7 min.',NULL),
('TEA:C2.2','WATCHED','LESSON_INT',10,'Intermediate lesson','Lesson','Link',0,'Slides 8-10, video 8-12 min.',NULL),
('TEA:C2.3','WATCHED','LESSON_ADV',10,'Advanced lesson','Lesson','Link',0,'Slides 11-19, video 13-20 min.',NULL),
('TEA:A1','PLAN','BP_TEA',10,'Which tea?','Tea','Choice',1,NULL,'Black|Green|White|Oolong|Herbal|Fruit'),
('TEA:A1','PLAN','BP_TEMP',20,'Hot or iced?','Hot or iced','Choice',1,NULL,'Hot|Iced'),
('TEA:A1','PLAN','BP_VESSEL',30,'Mug or pot?','Mug or pot','Choice',1,NULL,'Mug|Pot'),
('TEA:A1','PLAN','BP_CUPS',40,'How many cups?','Cups','Number',1,NULL,NULL),
('TEA:A1','PLAN','BP_EXTRAS',50,'Milk, lemon or neither?','Extras','Choice',1,'Milk and lemon together curdle: the plan warns you.','Milk|Lemon|Neither');

---------------------------------------------------------------------------------------------- build them
DECLARE @P nvarchar(20), @Kb varchar(10), @Name nvarchar(80), @Kind varchar(20), @Descr nvarchar(1000), @Summ nvarchar(400), @Msg nvarchar(400);
DECLARE @Built TABLE (PB varchar(10), PlaybooksID nvarchar(20));
BEGIN TRAN;
DECLARE pb CURSOR LOCAL FAST_FORWARD FOR SELECT PB, Name, Kind, Descr, Summ FROM @PB;
OPEN pb; FETCH pb INTO @Kb, @Name, @Kind, @Descr, @Summ;
WHILE @@FETCH_STATUS = 0 BEGIN
    INSERT INTO QWS.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
           PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
    VALUES (@Active, @Org, @Lib, @Name, @Descr, @Summ, @Kind, '1.0', 1, 0, QWS.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Now, @By);
    SELECT TOP 1 @P = PlaybooksID FROM QWS.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
    INSERT @Built VALUES (@Kb, @P);

    INSERT INTO QWS.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question,
           Guidance, RequirementText, WhyItMatters, Weighting, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, q.K, q.Sec, q.Ord, q.Num, q.Title, q.Plain, q.Plain, q.Guidance, q.Teaches, q.Why, 1, 1, '1.0', @Now, @By
    FROM   @Q q WHERE q.PB = @Kb ORDER BY q.Ord;

    INSERT INTO QWS.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Score,
           RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, nq.Playbooks_QuestionsID, a.AK, a.Ord, a.Plain, a.Plain, a.Score, 0, 1, '1.0', @Now, @By
    FROM   @A a JOIN QWS.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = a.QK
    ORDER  BY nq.DisplayOrder, a.Ord;

    INSERT INTO QWS.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
           HelpText, Options, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, na.Playbooks_AnswersID, d.DK, d.Ord, d.Prompt, d.Name, QWS.KW('ResponseType', d.Type), d.Req, d.Help, d.Opts, 1, '1.0', @Now, @By
    FROM   @D d
    JOIN   QWS.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = d.QK
    JOIN   QWS.Playbooks_Answers na ON na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID AND na.AnswerKey = d.AK
    ORDER  BY d.QK, d.Ord;

    SET @Msg = CONCAT(N'Version 1.0 written: ', @Name, N' (', @Kind, N').');
    EXEC QWS.Notes_Log 'Playbooks', @P, @Msg, NULL, @By;
    SET @Msg = CONCAT(@Name, ': ', (SELECT COUNT(*) FROM QWS.Playbooks_Questions WHERE PlaybooksID = @P), ' questions, ',
                     (SELECT COUNT(*) FROM QWS.Playbooks_Answers WHERE PlaybooksID = @P), ' answers, ',
                     (SELECT COUNT(*) FROM QWS.Playbooks_AnswerData WHERE PlaybooksID = @P), ' answer data');
    PRINT @Msg;
    FETCH pb INTO @Kb, @Name, @Kind, @Descr, @Summ;
END
CLOSE pb; DEALLOCATE pb;
COMMIT;

---------------------------------------------------------------------------------------------- published, then downloaded
DECLARE @Store nvarchar(20), @Client nvarchar(20),
        @Community nvarchar(20) = QWS.GETOrganisationID('GETID', '/QwikWins Public Community'),
        @Acme nvarchar(20) = QWS.GETOrganisationID('GETID', '/Acme Cafes Ltd');
DECLARE pub CURSOR LOCAL FAST_FORWARD FOR SELECT PB, PlaybooksID FROM @Built;
OPEN pub; FETCH pub INTO @Kb, @P;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC QWS.Playbook_Manage @inCmd = 'SUBMIT', @inPlaybookID = @P, @inType = 'Configure', @inPrice = 0, @inBy = @By;
    SELECT TOP 1 @Store = PlaybooksID FROM QWS.Playbooks WHERE SourcePlaybooksID = @P AND LevelID = QWS.KW('PlaybookLevel', 'Store') ORDER BY ID DESC;
    EXEC QWS.Playbook_Manage @inCmd = 'APPROVE', @inPlaybookID = @Store, @inBy = @By;
    -- QwikWins Public Community takes all three; Acme the course and the brew planner
    DECLARE cl CURSOR LOCAL FAST_FORWARD FOR
        SELECT @Community UNION ALL SELECT @Acme WHERE @Kb IN ('COURSE', 'APP');
    OPEN cl; FETCH cl INTO @Client;
    WHILE @@FETCH_STATUS = 0 BEGIN
        EXEC sp_set_session_context N'QWS.OrgID', @Client;
        EXEC QWS.Playbook_Manage @inCmd = 'DOWNLOAD', @inPlaybookID = @Store, @inBy = @By;
        FETCH cl INTO @Client;
    END
    CLOSE cl; DEALLOCATE cl;
    EXEC sp_set_session_context N'QWS.OrgID', NULL;
    FETCH pub INTO @Kb, @P;
END
CLOSE pub; DEALLOCATE pub;

SELECT Organisation = QWS.GETOrganisationID('GETNAME', p.OrganisationsID), Level = QWS.KWName(p.LevelID), p.ShortName, Kind = p.StandardName,
       Status = QWS.KWName(p.PublishStatusID),
       Questions = (SELECT COUNT(*) FROM QWS.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID),
       Answers = (SELECT COUNT(*) FROM QWS.Playbooks_Answers a WHERE a.PlaybooksID = p.PlaybooksID)
FROM   QWS.Playbooks p ORDER BY p.ID;
