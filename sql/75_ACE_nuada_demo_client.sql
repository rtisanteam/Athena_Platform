/*  75_ACE_nuada_demo_client.sql  (Athena-CE, 4 Dec 2026)

    Rab, 4 Dec 2026: "relook at the playbook CHAS and add groups that could be targets of the questions and then add the
    playbook to the org Nuada Demo Client and create test users as we have for other demo orgs".
      1. CHAS End-to-End Delivery (NuadaAlliance's Library, sql/69): every step's Responsible and Accountable group is a
         real group a person can be in (the diagram's "any team" START steps belong to the Business Owner, the area that
         needs the change), so My actions finds them.
      2. The nine groups, in NuadaAlliance and Nuada Demo Client (alongside the standard twelve).
      3. Nuada Demo Client's people, named for their role as in the other demo clients (no passwords: Rab sets them on
         each user's page), in their groups with their RACI letter. Fiona Org-Admin is the organisation's administrator.
      4. The playbook copied into Nuada Demo Client's Library, and a sample project workbook made from it, filled with
         sample data as a project part-way through (Workbook_SampleData), so each person has actions and the Timeline
         shows a project.
    Safe to run again (each part only if missing).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Alliance nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oLoginCode = 'ACENUAD'),
        @Demo nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'Nuada Demo Client'),
        @Name nvarchar(80) = N'CHAS End-to-End Delivery', @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library'),
        @Src nvarchar(20), @Copy nvarchar(20), @W nvarchar(20), @Now datetime = GETDATE(), @By varchar(20) = 'Setup';
IF @Alliance IS NULL OR @Demo IS NULL BEGIN RAISERROR('NuadaAlliance (ACENUAD) or Nuada Demo Client was not found.', 16, 1); RETURN; END
SELECT TOP 1 @Src = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Alliance AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
IF @Src IS NULL BEGIN RAISERROR('CHAS End-to-End Delivery is not in NuadaAlliance''s Library (sql/69 first).', 16, 1); RETURN; END

---------------------------------------------------------------------------------------------- 1. who each step belongs to
DECLARE @Own TABLE (K varchar(40), R nvarchar(100), A nvarchar(100));
INSERT @Own VALUES
('CHAS:N1','Business Owner','Project Sponsor'), ('CHAS:N2','Project Sponsor','Project Sponsor'), ('CHAS:N3','Business Owner','Project Sponsor'),
('CHAS:N4','Business Owner','PMO'),
('CHAS:E1','Project Sponsor','Project Sponsor'), ('CHAS:E2','Business Owner','Project Sponsor'), ('CHAS:E3','Project Board','Project Board'),
('CHAS:E4','PMO','PMO'), ('CHAS:E5','PMO','PMO'), ('CHAS:E6','PMO','Project Sponsor'),
('CHAS:D1','Development','Development'), ('CHAS:D2','Product Management','Product Management'), ('CHAS:D3','PMO','Product Management'),
('CHAS:D4','PMO','Product Management'), ('CHAS:D5','PMO','Project Sponsor'), ('CHAS:D6','PMO','PMO'),
('CHAS:V1','PMO','PMO'), ('CHAS:V2','PMO','PMO'), ('CHAS:V3','Development','Development'), ('CHAS:V4','PMO','Product Management'),
('CHAS:V5','Product Management','Product Management'), ('CHAS:V6','Product Management','Product Management'), ('CHAS:V7','Development','Product Management'),
('CHAS:V8','Development','Product Management'), ('CHAS:V9','PMO','Project Sponsor'), ('CHAS:V10','PMO','PMO'),
('CHAS:V11','Development','Development'), ('CHAS:V12','Business Testing (UAT)','Business Owner'), ('CHAS:V13','PMO','PMO'),
('CHAS:V14','Project Sponsor','Project Sponsor'),
('CHAS:T1','CAB & Release','CAB & Release'), ('CHAS:T2','CAB & Release','CAB & Release'), ('CHAS:T3','PMO','Project Sponsor'),
('CHAS:T4','PMO','PMO'), ('CHAS:T5','PMO','PMO'),
('CHAS:R1','Sales & Marketing','Project Sponsor'), ('CHAS:R2','Sales & Marketing','Project Sponsor');

DECLARE @G TABLE (Name nvarchar(100), Descr nvarchar(400));
INSERT @G VALUES
('Business Owner', 'The business area that needs the change: raises the need and writes the business case'),
('Project Sponsor', 'Sponsors the project: approves the business case, the delivery plan and the release'),
('Project Board', 'Reviews, approves and prioritises projects'),
('PMO', 'Project Management Office and Business Partners: set-up, planning, governance and reporting'),
('Product Management', 'Product Managers and Owners: discovery, backlog, UX and priorities'),
('Development', 'Secure development, testing and change'),
('Business Testing (UAT)', 'Business team testing: user acceptance testing and sign-off'),
('CAB & Release', 'Change Advisory Board and the release into production'),
('Sales & Marketing', 'Go to market, and the value delivered against the business case');

DECLARE @P TABLE (Seq int identity, First nvarchar(30), Last nvarchar(30), Job nvarchar(100), Role varchar(20));
INSERT @P (First, Last, Job, Role) VALUES
('Fiona', 'Org-Admin', 'Managing Director', 'OrgAdmin'),
('Nadia', 'Board-Chair', 'Chief Executive', 'User'),
('Oliver', 'Project-Sponsor', 'Operations Director', 'User'),
('Ben', 'Business-Owner', 'Head of Customer Services', 'User'),
('Priya', 'PMO-Lead', 'Project Manager (Business Partner)', 'User'),
('Marcus', 'Product-Owner', 'Product Manager', 'User'),
('Leo', 'Developer', 'Lead Developer', 'User'),
('Hana', 'UAT-Tester', 'Business Analyst', 'User'),
('Carl', 'Release-Manager', 'IT Operations Manager', 'User'),
('Sofia', 'Marketing-Lead', 'Marketing Manager', 'User');

DECLARE @M TABLE (Who nvarchar(30), Grp nvarchar(100), RACI char(1));
INSERT @M VALUES
('Fiona', 'Project Board', 'R'), ('Fiona', 'PMO', 'A'),
('Nadia', 'Project Board', 'A'), ('Nadia', 'Project Sponsor', 'I'),
('Oliver', 'Project Sponsor', 'A'), ('Oliver', 'Project Board', 'R'),
('Ben', 'Business Owner', 'A'), ('Ben', 'Project Sponsor', 'C'),
('Priya', 'PMO', 'R'), ('Priya', 'Project Board', 'I'),
('Marcus', 'Product Management', 'A'), ('Marcus', 'Business Owner', 'R'),
('Leo', 'Development', 'R'), ('Leo', 'CAB & Release', 'C'),
('Hana', 'Business Testing (UAT)', 'R'), ('Hana', 'Product Management', 'R'),
('Carl', 'CAB & Release', 'A'), ('Carl', 'Development', 'A'),
('Sofia', 'Sales & Marketing', 'R'), ('Sofia', 'Business Owner', 'C');

BEGIN TRAN;
-- 1. the Library playbook's owners
UPDATE q SET ResponsibleGroup = o.R, AccountableGroup = o.A, Modified = @Now, ModifiedBy = @By
FROM ACE.Playbooks_Questions q JOIN @Own o ON o.K = q.QuestionKey
WHERE q.PlaybooksID = @Src AND (ISNULL(q.ResponsibleGroup, '') <> o.R OR ISNULL(q.AccountableGroup, '') <> o.A);
PRINT CONCAT('Owners set on ', @@ROWCOUNT, ' step(s).');

-- 2. the groups, in both organisations
DECLARE @org nvarchar(20), @gName nvarchar(100), @gDesc nvarchar(400);
DECLARE gc CURSOR LOCAL FAST_FORWARD FOR
    SELECT o.Org, g.Name, g.Descr FROM (VALUES (@Alliance), (@Demo)) o (Org) CROSS JOIN @G g
    WHERE NOT EXISTS (SELECT 1 FROM ACE.Groups x WHERE x.OrganisationsID = o.Org AND x.gName = g.Name);
OPEN gc; FETCH gc INTO @org, @gName, @gDesc;
WHILE @@FETCH_STATUS = 0 BEGIN EXEC ACE.Groups_Manage 'ADDGROUP', @inOrg = @org, @inGroup = @gName, @inDescription = @gDesc, @inBy = @By; FETCH gc INTO @org, @gName, @gDesc; END
CLOSE gc; DEALLOCATE gc;

-- 3. the people and their groups
DECLARE @i int = 1, @n int = (SELECT COUNT(*) FROM @P), @f nvarchar(30), @l nvarchar(30), @j nvarchar(100), @r varchar(20), @mail varchar(60);
WHILE @i <= @n BEGIN
    SELECT @f = First, @l = Last, @j = Job, @r = Role FROM @P WHERE Seq = @i;
    SET @mail = LOWER(CONCAT(@f, '.', @l, '@nuada-democlient.example'));
    IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = @Demo AND uEmailAddress = @mail)
        EXEC ACE.Users_Manage 'ADD', @Demo, @inFirstName = @f, @inLastName = @l, @inEmail = @mail, @inJobTitle = @j, @inRole = @r, @inBy = @By;
    SET @i += 1;
END
DECLARE @who nvarchar(100), @grp nvarchar(100), @raci char(1);
DECLARE mc CURSOR LOCAL FAST_FORWARD FOR
    SELECT LOWER(CONCAT(p.First, '.', p.Last, '@nuada-democlient.example')), m.Grp, m.RACI FROM @M m JOIN @P p ON p.First = m.Who
    WHERE NOT EXISTS (SELECT 1 FROM ACE.Groups_Members x JOIN ACE.Groups gg ON gg.GroupsID = x.GroupsID JOIN ACE.Users u ON u.UsersID = x.UsersID
                      WHERE gg.OrganisationsID = @Demo AND gg.gName = m.Grp AND u.uEmailAddress = LOWER(CONCAT(p.First, '.', p.Last, '@nuada-democlient.example')));
OPEN mc; FETCH mc INTO @who, @grp, @raci;
WHILE @@FETCH_STATUS = 0 BEGIN EXEC ACE.Groups_Manage 'ADDMEMBER', @inOrg = @Demo, @inGroup = @grp, @inUser = @who, @inRACI = @raci, @inBy = @By; FETCH mc INTO @who, @grp, @raci; END
CLOSE mc; DEALLOCATE mc;

-- 4. the playbook in Nuada Demo Client's Library, and a sample project
IF NOT EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Demo AND LevelID = @Lib AND ShortName = @Name) BEGIN
    INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
           PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
    SELECT StatusID, @Demo, @Lib, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
           ACE.KW('PublishStatus', 'Draft'), @Alliance, 0, Currency, @Now, @By
    FROM ACE.Playbooks WHERE PlaybooksID = @Src;
    SELECT TOP 1 @Copy = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Demo AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
    -- Playbook_CopyTree runs only inside another procedure (a guard): sp_executesql is one level in
    EXEC sp_executesql N'EXEC ACE.Playbook_CopyTree @inFromID = @f, @inToID = @t, @inBy = @b', N'@f nvarchar(20), @t nvarchar(20), @b varchar(20)', @f = @Src, @t = @Copy, @b = @By;
    EXEC ACE.Notes_Log 'Playbooks', @Copy, N'Copied from NuadaAlliance''s Library for the demonstration.', NULL, @By;
END
SELECT TOP 1 @Copy = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Demo AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
IF NOT EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Demo AND Title = N'CHAS sample project - Member portal') BEGIN
    EXEC ACE.Playbook_Manage 'CREATEWORKBOOK', @Copy, @inTitle = N'CHAS sample project - Member portal', @inBy = @By;
    SELECT TOP 1 @W = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Demo AND Title = N'CHAS sample project - Member portal' ORDER BY ID DESC;
    EXEC ACE.Workbook_SampleData 'FILL', @W, @By;
END
COMMIT;

SELECT CONCAT('PEOPLE|', u.uFullName, ' | ', u.uLoginAccount, ' | ', ACE.KWName(u.uRoleID), ' | ', u.uJobTitle, ' | ',
              (SELECT STRING_AGG(CONCAT(g.gName, ' ', m.gmRACI), ', ') FROM ACE.Groups_Members m JOIN ACE.Groups g ON g.GroupsID = m.GroupsID WHERE m.UsersID = u.UsersID))
FROM ACE.Users u WHERE u.OrganisationsID = @Demo ORDER BY u.ID;


