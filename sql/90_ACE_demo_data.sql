/*  AthenaCE - demo data for ACEDemo:
      1. its own copy of the ISO 27001 library playbook and a full workbook
      2. a fictional team (addresses on the reserved .example domain) with job titles, placed in the
         ISO groups with RACI roles - every group gets one Accountable and at least one Responsible
    Uses sqlcmd variable pbVersion (the library version to copy). Skips anything that already exists.
        sqlcmd ... -v pbVersion=1.0 -i 90_ACE_demo_data.sql
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @pbName  varchar(60) = 'ISO/IEC 27001:2022 Information Security',
        @Version varchar(10) = '$(pbVersion)',
        @DemoID  varchar(20) = ACE.GETOrganisationID('GETID', '/ACEDemo'),
        @LibID   varchar(20),
        @ColID   varchar(20);

IF @DemoID IS NULL BEGIN
    INSERT INTO ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry, oNotes, Created, CreatedBy)
    VALUES (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), 'ACEDemo', 'ACE',
            ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'), 'TBC', 'TBC', 'United Kingdom',
            'Demonstration customer - copies library playbooks into its Collection.', GETDATE(), 'System');
    SET @DemoID = ACE.GETOrganisationID('GETID', '/ACEDemo');
    UPDATE ACE.Organisations SET oLoginCode = ACE.GenerateOrgCode(oName, OrganisationsID) WHERE OrganisationsID = @DemoID AND oLoginCode IS NULL;
    INSERT INTO ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
    SELECT k.StatusID, @DemoID, k.kName, k.kDescription, GETDATE(), 'Demo'
    FROM   ACE.Keywords k WHERE k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') AND k.kCategoryName = 'DefaultGroup';
    PRINT 'Created ACEDemo.';
END

SELECT @LibID = Playbooks_LibraryID FROM ACE.Playbooks_Library
WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/AthenaCE') AND pbName = @pbName AND pbVersion = @Version;
IF @LibID IS NULL BEGIN RAISERROR('Library playbook %s v%s not found - run 02 first.', 16, 1, @pbName, @Version); RETURN; END

SELECT @ColID = Playbooks_CollectionID FROM ACE.Playbooks_Collection
WHERE  OrganisationsID = @DemoID AND pbName = @pbName AND pbVersion = @Version;

IF @ColID IS NULL BEGIN
    EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @LibID, '/ACEDemo';
    SELECT @ColID = Playbooks_CollectionID FROM ACE.Playbooks_Collection
    WHERE  OrganisationsID = @DemoID AND pbName = @pbName AND pbVersion = @Version;
END
ELSE PRINT 'ACEDemo already has collection ' + @ColID + ' - not copied again.';

IF NOT EXISTS (SELECT 1 FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @ColID)
    EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @ColID;
ELSE PRINT 'ACEDemo collection ' + @ColID + ' already has a workbook - none created.';
GO

---------------------------------------------------------------------------------------------- demo team
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Team TABLE (Seq int IDENTITY, FirstName varchar(30), LastName varchar(30), Email varchar(60), JobTitle varchar(100), Roles varchar(400));
INSERT INTO @Team (FirstName, LastName, Email, JobTitle, Roles) VALUES
    ('Sarah',  'Mitchell', 'sarah.mitchell@acedemo.example', 'Chief Executive Officer',           'Executive:A; Finance:A; HR:A; Legal & Privacy:A; Internal Audit:A; Operations:A; Security:I'),
    ('Billy',  'Jones',    'billy.jones@acedemo.example',    'Chief Financial Officer',           'Finance:I; Executive:R; Procurement:A'),
    ('Terry',  'Smith',    'terry.smith@acedemo.example',    'Billing Clerk',                     'Finance:R'),
    ('Priya',  'Shah',     'priya.shah@acedemo.example',     'Chief Information Security Officer','Security:A; Security Operations:A; Executive:C'),
    ('Daniel', 'Okafor',   'daniel.okafor@acedemo.example',  'ISMS Coordinator',                  'Security:R; Internal Audit:C'),
    ('Tom',    'Reed',     'tom.reed@acedemo.example',       'IT Manager',                        'IT:A; Development:A; Security:C'),
    ('Lucy',   'Grant',    'lucy.grant@acedemo.example',     'Systems Administrator',             'IT:R; Security Operations:R'),
    ('Mark',   'Evans',    'mark.evans@acedemo.example',     'Development Lead',                  'Development:R'),
    ('Hannah', 'Brooks',   'hannah.brooks@acedemo.example',  'HR Manager',                        'HR:R'),
    ('George', 'Hill',     'george.hill@acedemo.example',    'Facilities Manager',                'Facilities:R'),
    ('Nina',   'Ward',     'nina.ward@acedemo.example',      'Operations Manager',                'Operations:R; Facilities:A'),
    ('Emma',   'Clarke',   'emma.clarke@acedemo.example',    'Legal Counsel and DPO',             'Legal & Privacy:R'),
    ('Raj',    'Patel',    'raj.patel@acedemo.example',      'Procurement Manager',               'Procurement:R'),
    ('Olivia', 'Turner',   'olivia.turner@acedemo.example',  'Internal Auditor',                  'Internal Audit:R');

-- result sets from the procedures are captured so the log stays readable
DECLARE @Sink TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max),
                     c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max));
DECLARE @USink TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                      c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));   -- Users_View
DECLARE @Org varchar(20) = ACE.GETOrganisationID('GETID', '/ACEDemo'),
        @i int = 1, @max int = (SELECT MAX(Seq) FROM @Team),
        @First varchar(30), @Last varchar(30), @Email varchar(60), @Title varchar(100), @Roles varchar(400),
        @Group varchar(60), @RACI char(1), @UsersAdded int = 0, @RolesAdded int = 0;

WHILE @i <= @max BEGIN
    SELECT @First = FirstName, @Last = LastName, @Email = Email, @Title = JobTitle, @Roles = Roles FROM @Team WHERE Seq = @i;

    IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = @Org AND uEmailAddress = @Email) BEGIN
        INSERT @USink EXEC ACE.Users_Manage 'ADD', '/ACEDemo', @inFirstName = @First, @inLastName = @Last, @inEmail = @Email, @inJobTitle = @Title, @inBy = 'Demo';
        SET @UsersAdded += 1;
    END

    DECLARE r CURSOR LOCAL FAST_FORWARD FOR
        SELECT trim(LEFT(value, CHARINDEX(':', value) - 1)), trim(SUBSTRING(value, CHARINDEX(':', value) + 1, 1))
        FROM   STRING_SPLIT(@Roles, ';') WHERE trim(value) <> '';
    OPEN r; FETCH NEXT FROM r INTO @Group, @RACI;
    WHILE @@FETCH_STATUS = 0 BEGIN
        IF NOT EXISTS (SELECT 1 FROM ACE.Groups_Members_View WHERE OrganisationsID = @Org AND GroupName = @Group AND uEmailAddress = @Email) BEGIN
            INSERT @Sink EXEC ACE.Groups_Manage 'ADDMEMBER', @inOrg = '/ACEDemo', @inGroup = @Group, @inUser = @Email, @inRACI = @RACI, @inBy = 'Demo';
            SET @RolesAdded += 1;
        END
        FETCH NEXT FROM r INTO @Group, @RACI;
    END
    CLOSE r; DEALLOCATE r;
    SET @i += 1;
END

PRINT CONCAT('Demo team: ', @UsersAdded, ' users and ', @RolesAdded, ' group roles added.');
GO

-- the CEO administers the demo organisation
IF EXISTS (SELECT 1 FROM ACE.Users_View WHERE Organisation = 'ACEDemo' AND Email = 'sarah.mitchell@acedemo.example' AND ISNULL(Role, '') <> 'OrgAdmin') BEGIN
    DECLARE @U TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                      c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));
    INSERT @U EXEC ACE.Users_Manage 'UPDATE', '/ACEDemo', @inUser = 'sarah.mitchell@acedemo.example', @inRole = 'OrgAdmin', @inBy = 'Demo';
    PRINT 'Sarah Mitchell set as ACEDemo OrgAdmin.';
END
GO

