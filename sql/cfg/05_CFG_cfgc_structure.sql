/*  05_CFG_cfgc_structure.sql  (11 Nov 2026 - the Cash for Growth Club structure; 6.11.11.004: each its own organisation)

    Every organisation is at the top of its own tree:
    CFGC Administration          the portal operator, no clients below it. Portal Admins (Rab Bassi): the whole system
    Cash for Growth Club         the CFGC business, the app admin organisation: owns the master playbook library. Its Org
                                 Admins have full access to every organisation except CFGC Administration (records and
                                 settings, and can view as their people); its Users can read them
    EXN                          client
    Nova Forge                   client, with its subsidiaries
        Nova Forge Spain         subsidiary
        Nova Forge USA           subsidiary
    Seismic                      client

    People in Cash for Growth Club (Org Admins): Nick Wright (moved here from CFGC Administration), Rab Bassi (a second
    account, alongside his Portal Admin one)
    Sign-ins are created without a password; temporary passwords are given privately. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. each its own organisation; Cash for Growth Club is the app admin organisation
IF CFG.GETOrganisationID('GETID', '/Cash for Growth Club') IS NULL BEGIN RAISERROR('Run 03_CFG_identity_seed.sql first (Cash for Growth Club).', 16, 1); RETURN; END
DECLARE @o varchar(81);
DECLARE top_ CURSOR LOCAL FAST_FORWARD FOR
    SELECT '/' + oName FROM CFG.Organisations
    WHERE  oName IN ('Cash for Growth Club', 'EXN', 'Nova Forge', 'Seismic') AND ParentOrganisationsID IS NOT NULL;
OPEN top_; FETCH NEXT FROM top_ INTO @o;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC CFG.Organisations_Manage 'SETPARENT', @inOrg = @o, @inParent = NULL;
    FETCH NEXT FROM top_ INTO @o;
END
CLOSE top_; DEALLOCATE top_;

-- the System setting that makes Cash for Growth Club the app admin organisation (03 adds it on a new build)
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System');
IF NOT EXISTS (SELECT 1 FROM CFG.Keywords WHERE OrganisationsID = @Sys AND kCategoryName = 'Security' AND kName = 'AppAdminOrganisation')
    INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
    VALUES (@Sys, CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), 'CFG.GetAccessLevel', 'Security', 'AppAdminOrganisation',
            'CFGCLUB', 8, GETDATE(), 'System');
UPDATE CFG.Organisations SET oNotes = 'Cash for Growth Club (CFGC), the app admins: owns the master library of playbooks (e.g. the Accounts Receivable Model); its Org Admins work in every organisation except CFGC Administration.',
                             Modified = GETDATE(), ModifiedBy = 'System'
WHERE  oLoginCode = 'CFGCLUB' AND oNotes NOT LIKE '%the app admins%';
GO

---------------------------------------------------------------------------------------------- 2. Nova Forge's offices
IF CFG.GETOrganisationID('GETID', '/Nova Forge Spain') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'Nova Forge Spain', @inType = 'Customer', @inSchema = 'CFG', @inCode = 'CFGNOVAES',
         @inParent = '/Nova Forge', @inCountry = 'Spain', @inNotes = 'Demo office of Nova Forge.';
IF CFG.GETOrganisationID('GETID', '/Nova Forge USA') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'Nova Forge USA', @inType = 'Customer', @inSchema = 'CFG', @inCode = 'CFGNOVAUS',
         @inParent = '/Nova Forge', @inCountry = 'United States', @inNotes = 'Demo office of Nova Forge.';
UPDATE CFG.Organisations SET oLogoPath = '/images/orgs/cfgnova.svg', Modified = GETDATE(), ModifiedBy = 'System'
WHERE  oLoginCode IN ('CFGNOVAES', 'CFGNOVAUS') AND ISNULL(oLogoPath, '') = '';
GO

---------------------------------------------------------------------------------------------- 3. Nick Wright: Org Admin in Cash for Growth Club
DECLARE @Club nvarchar(20) = CFG.GETOrganisationID('GETID', '/Cash for Growth Club'),
        @Admin nvarchar(20) = CFG.GETOrganisationID('GETID', '/CFGC Administration'),
        @OrgAdmin nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'UserRole', 'OrgAdmin'),
        @Nick nvarchar(20);
SELECT @Nick = UsersID FROM CFG.Users WHERE uEmailAddress = 'nick@supplychainexcellence.co.uk' AND OrganisationsID = @Admin;
IF @Nick IS NOT NULL
BEGIN   -- move him, with his sign-in (same user ID and password; his company code becomes CFGClub)
    UPDATE CFG.Users  SET OrganisationsID = @Club, uRoleID = @OrgAdmin, uJobTitle = ISNULL(uJobTitle, 'CFGC Admin'),
                          Modified = GETDATE(), ModifiedBy = 'System' WHERE UsersID = @Nick;
    UPDATE CFG.Logins SET OrganisationsID = @Club, Modified = GETDATE(), ModifiedBy = 'System' WHERE UsersID = @Nick;
    DELETE CFG.Groups_Members WHERE UsersID = @Nick;
    PRINT 'Nick Wright moved to Cash for Growth Club as Org Admin.';
END
ELSE IF NOT EXISTS (SELECT 1 FROM CFG.Users WHERE uEmailAddress = 'nick@supplychainexcellence.co.uk' AND OrganisationsID = @Club)
    EXEC CFG.Users_Manage 'ADD', @inOrg = '/Cash for Growth Club', @inFirstName = 'Nick', @inLastName = 'Wright',
         @inEmail = 'nick@supplychainexcellence.co.uk', @inJobTitle = 'CFGC Admin', @inRole = 'OrgAdmin';
GO

---------------------------------------------------------------------------------------------- 4. Rab Bassi: a Cash for Growth Club account too
IF NOT EXISTS (SELECT 1 FROM CFG.Users WHERE uEmailAddress = 'rab@rtisan.co.uk' AND OrganisationsID = CFG.GETOrganisationID('GETID', '/Cash for Growth Club'))
    EXEC CFG.Users_Manage 'ADD', @inOrg = '/Cash for Growth Club', @inFirstName = 'Rab', @inLastName = 'Bassi',
         @inEmail = 'rab@rtisan.co.uk', @inJobTitle = 'CFGC Admin', @inRole = 'OrgAdmin';
GO

---------------------------------------------------------------------------------------------- 5. sign-ins for Cash for Growth Club people
DECLARE @u nvarchar(20);
DECLARE su CURSOR LOCAL FAST_FORWARD FOR
    SELECT u.UsersID FROM CFG.Users u
    WHERE  u.OrganisationsID = CFG.GETOrganisationID('GETID', '/Cash for Growth Club')
    AND    NOT EXISTS (SELECT 1 FROM CFG.Logins l WHERE l.UsersID = u.UsersID);
OPEN su; FETCH NEXT FROM su INTO @u;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC CFG.Logins_Manage 'CREATE', @inOrg = 'CFGCLUB', @inUser = @u;
    FETCH NEXT FROM su INTO @u;
END
CLOSE su; DEALLOCATE su;
GO

SELECT Organisation = REPLICATE('    ', t.Level) + t.Organisation, t.LoginCode, t.OrgType, t.Users, t.IsAdminOrg, t.IsAppAdminOrg
FROM   CFG.Organisations_Tree_View t ORDER BY t.Path;
SELECT Organisation = o.oName, Code = o.oLoginCode, Person = u.uFullName, UserID = l.LoginAccount, Role = r.kName
FROM   CFG.Users u JOIN CFG.Organisations o ON o.OrganisationsID = u.OrganisationsID
LEFT JOIN CFG.Logins l ON l.UsersID = u.UsersID LEFT JOIN CFG.Keywords r ON r.KeywordsID = u.uRoleID
WHERE  o.oLoginCode IN ('CFGADMIN', 'CFGCLUB') ORDER BY o.oName, u.uLastName;
GO
