/*  78_change_blockers_public.sql  (QwikWins, 5 Dec 2026)

    Rab, 5 Dec 2026 (docs/public-offer-design.md, phase 1): John Elford's public page and the Change Blockers offer.
      - The JE-Recovery Learning System (QWSJERLS) gets its public page, address JERLS (/welcome/JERLS), switched on; people
        who register join it. The welcome text is a first draft for John to change on the Organisation record.
      - The Change Blockers diagnostic workbook (John Elford, QWSJEO) is offered on it: free, available now.
      - One course per Change Blockers domain (15, from the diagnostic's dimensions CB_D01 ... CB_D15): a Library course
        in John Elford's Library and a workbook made from it, offered as Coming soon, Cost TBC. Each card says what the
        domain is (the diagnostic's own description of it) and what the module will help with; John can reword them
        (Organisation record > Public page > What the page offers > Change). They have no steps yet.
    6 Dec 2026: the modules are made in the JE-Recovery Learning System (Rab), not John Elford; 80 moved the first ones
    and gave them Rab's descriptions.
    Run after sql/77_public_offers.ps1. Safe to run again: what exists is left as it is (a course already in the Library
    by that name is not made again, and the page and offers are only set when they have none yet).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @JEO nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJEO'),
        @RLS nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJERLS'),
        @Lib nvarchar(20) = QWS.KW('PlaybookLevel', 'Library'), @Wbk nvarchar(20) = QWS.KW('PlaybookLevel', 'Workbook'),
        @Design nvarchar(20), @Diag nvarchar(20), @Json nvarchar(max), @Name nvarchar(80), @Key varchar(40), @Desc nvarchar(1000),
        @Guid nvarchar(1000), @Ord int, @Course nvarchar(20), @Wb nvarchar(20), @Card nvarchar(2000);
IF @JEO IS NULL OR @RLS IS NULL BEGIN RAISERROR('John Elford (QWSJEO) or the JE-Recovery Learning System (QWSJERLS) was not found.', 16, 1); RETURN; END
SELECT TOP 1 @Design = PlaybooksID FROM QWS.Playbooks WHERE OrganisationsID IN (@JEO, @RLS) AND LevelID = @Lib AND ShortName = 'Change Blockers diagnostic' ORDER BY ID DESC;
SELECT TOP 1 @Diag = PlaybooksID FROM QWS.Playbooks WHERE OrganisationsID IN (@JEO, @RLS) AND LevelID = @Wbk AND ShortName = 'Change Blockers diagnostic' ORDER BY ID DESC;
IF @Design IS NULL OR @Diag IS NULL BEGIN RAISERROR('The Change Blockers diagnostic (Library playbook and workbook) was not found in John Elford.', 16, 1); RETURN; END

-- 1. the public page of the JE-Recovery Learning System
IF NOT EXISTS (SELECT 1 FROM QWS.Public_Pages WHERE OrganisationsID = @RLS) BEGIN
    SET @Json = (SELECT PublicCode = 'JERLS', IsOn = CAST(1 AS bit), Title = 'Welcome to the JE-Recovery Learning System',
        Welcome = CONCAT('Change is hard, and it is rarely about willpower. Something gets in the way: we call these Change Blockers.', CHAR(10), CHAR(10),
                         'Start with the free Change Blockers diagnostic. It takes about ten minutes, and you will see your own summary straight away: ',
                         'where you are strongest, and where to focus first.', CHAR(10), CHAR(10),
                         'A module for each of the 15 Change Blockers is coming soon.'),
        Website = 'https://www.johnelford.org', FeedbackOn = CAST(1 AS bit), RegisterOn = CAST(1 AS bit) FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC QWS.Public_Manage 'PAGESAVE', @inOrgID = @RLS, @inValues = @Json, @inBy = 'Setup';
END

-- 2. the diagnostic: free, available now, first on the page
IF NOT EXISTS (SELECT 1 FROM QWS.Public_Workbooks WHERE PlaybooksID = @Diag)
    EXEC QWS.Public_Manage 'OFFERSAVE', @inPlaybookID = @Diag, @inBy = 'Setup',
         @inValues = N'{"IsPublic":true,"Availability":"Available","IsFree":true,"DisplayOrder":10,"GroupName":"Change Blockers","CardTitle":"The Change Blockers diagnostic",
"CardSummary":"Fifteen short questions about what gets in the way when you try to change. Your summary shows where you are strongest and where to focus first. Free, and about ten minutes."}';

-- 3. a course per domain: Library course, workbook, offered as Coming soon (Cost TBC)
DECLARE d CURSOR LOCAL FAST_FORWARD FOR
    SELECT DimensionKey, Name, Description, Guidance, DisplayOrder FROM QWS.Playbooks_Dimensions
    WHERE PlaybooksID = @Design AND IsIncluded = 1 ORDER BY DisplayOrder;
OPEN d; FETCH d INTO @Key, @Name, @Desc, @Guid, @Ord;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF NOT EXISTS (SELECT 1 FROM QWS.Playbooks WHERE OrganisationsID IN (@JEO, @RLS) AND LevelID = @Lib AND ShortName = @Name) BEGIN
        SET @Card = CONCAT(@Desc, CHAR(10), CHAR(10),
            CASE @Key WHEN 'CB_D01' THEN N'This module will help you uncover what can affect your emotional capacity, and techniques to monitor it and be more aware of your default behaviours.'
                      ELSE CONCAT(N'This module will help you uncover what lies behind ', LOWER(@Name), N', and techniques to notice your default behaviours and respond differently.') END);
        SET @Json = (SELECT Name = @Name, Summary = LEFT(@Card, 1000), Description = @Guid, Kind = 'Course' FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @r TABLE (PlaybooksID nvarchar(20));
        DELETE @r;
        INSERT @r EXEC QWS.Form_Design 'NEWFORM', @inValues = @Json, @inOrg = @RLS, @inBy = 'Setup';   -- 6 Dec: the modules belong to the JE-Recovery Learning System (80)
        SELECT @Course = PlaybooksID FROM @r;
        UPDATE QWS.Playbooks SET StandardName = 'Change Blockers', Modified = GETDATE(), ModifiedBy = 'Setup' WHERE PlaybooksID = @Course;
        EXEC QWS.Playbook_Manage 'CREATEWORKBOOK', @inPlaybookID = @Course, @inBy = 'Setup';
        SELECT TOP 1 @Wb = PlaybooksID FROM QWS.Playbooks WHERE SourcePlaybooksID = @Course AND LevelID = @Wbk ORDER BY ID DESC;
        SET @Json = (SELECT IsPublic = CAST(1 AS bit), Availability = 'ComingSoon', IsFree = CAST(0 AS bit), DisplayOrder = 100 + @Ord / 10, GroupName = 'Change Blockers',
                            CardSummary = @Card FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        EXEC QWS.Public_Manage 'OFFERSAVE', @inPlaybookID = @Wb, @inValues = @Json, @inBy = 'Setup';
    END
    FETCH d INTO @Key, @Name, @Desc, @Guid, @Ord;
END
CLOSE d; DEALLOCATE d;

-- 4. (5 Dec, the page shows one group at a time) the diagnostic and the domain courses are the Change Blockers group
UPDATE w SET GroupName = 'Change Blockers', Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   QWS.Public_Workbooks w JOIN QWS.Playbooks p ON p.PlaybooksID = w.PlaybooksID
WHERE  w.GroupName IS NULL AND p.OrganisationsID IN (@JEO, @RLS)
AND    (p.ShortName = 'Change Blockers diagnostic' OR p.StandardName = 'Change Blockers')
OR     w.GroupName IS NULL AND p.OrganisationsID = @RLS AND p.StandardName = 'Change Blockers';

-- what it made
SELECT CONCAT('PAGE|', p.PublicCode, '|', CASE WHEN p.IsOn = 1 THEN 'on' ELSE 'off' END, '|', o.oName) FROM QWS.Public_Pages p JOIN QWS.Organisations o ON o.OrganisationsID = p.OrganisationsID;
SELECT CONCAT('OFFER|', w.DisplayOrder, '|', COALESCE(w.CardTitle, p.Title, p.ShortName), '|', w.Availability, '|',
              CASE WHEN w.IsFree = 1 THEN 'Free' WHEN w.Price IS NULL THEN 'Cost TBC' ELSE CAST(w.Price AS varchar(20)) END, '|', ISNULL(w.GroupName, '-'), '|', ISNULL(p.PlaybookKind, '?'), '|', ISNULL(p.RunMode, '?'))
FROM QWS.Public_Workbooks w JOIN QWS.Playbooks p ON p.PlaybooksID = w.PlaybooksID ORDER BY w.DisplayOrder;
