/*  AthenaCE - ACE-DemoClient, the demonstration client Rtisan shows to prospective clients.

    1. creates ACE-DemoClient (company code ACED) with the default groups; renames the earlier "ACEDemo" if found
    2. removes the earlier demo team and its empty ISO workbook (release 6.11.2.001: ACE-DemoClient now holds an exact
       copy of the TF-DemoClient demo instead)
    The demo content itself (people, collections, workbooks, answers, evidence) is copied from TF-DemoClient by
    clients\13_ACE_DemoClient_copy.sql (ACE.Demo_CopyOrganisation), which runs after the TF-DemoClient scripts.
    Uses sqlcmd variable pbVersion (kept for the rebuild's calling convention). Safe to re-run.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Version varchar(10) = '$(pbVersion)',
        @DemoID  nvarchar(20) = ACE.GETOrganisationID('GETID', '/ACE-DemoClient');

---------------------------------------------------------------------------------------------- organisation
IF @DemoID IS NULL AND ACE.GETOrganisationID('GETID', '/ACEDemo') IS NOT NULL BEGIN
    UPDATE ACE.Organisations
    SET    oName = 'ACE-DemoClient', oNotes = 'Demonstration client for Rtisan prospects (a copy of the TF-DemoClient demo).',
           Modified = GETDATE(), ModifiedBy = 'Demo'
    WHERE  oName = 'ACEDemo';
    SET @DemoID = ACE.GETOrganisationID('GETID', '/ACE-DemoClient');
    PRINT 'Renamed ACEDemo to ACE-DemoClient.';
END

IF @DemoID IS NULL BEGIN
    INSERT INTO ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry, oNotes, Created, CreatedBy)
    VALUES (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), 'ACE-DemoClient', 'ACE',
            ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'), 'TBC', 'TBC', 'United Kingdom',
            'Demonstration client for Rtisan prospects (a copy of the TF-DemoClient demo).', GETDATE(), 'Demo');
    SET @DemoID = ACE.GETOrganisationID('GETID', '/ACE-DemoClient');
    UPDATE ACE.Organisations SET oLoginCode = ACE.GenerateOrgCode(oName, OrganisationsID) WHERE OrganisationsID = @DemoID AND oLoginCode IS NULL;
    PRINT 'Created ACE-DemoClient.';
END

-- reports into AthenaCE (release 6.11.2.001)
UPDATE ACE.Organisations SET ParentOrganisationsID = ACE.GETOrganisationID('GETID', '/AthenaCE'), Modified = GETDATE(), ModifiedBy = 'Demo'
WHERE  OrganisationsID = @DemoID AND ISNULL(ParentOrganisationsID, '') <> ACE.GETOrganisationID('GETID', '/AthenaCE');

INSERT INTO ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
SELECT k.StatusID, @DemoID, k.kName, k.kDescription, GETDATE(), 'Demo'
FROM   ACE.Keywords k
WHERE  k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') AND k.kCategoryName = 'DefaultGroup'
AND    NOT EXISTS (SELECT 1 FROM ACE.Groups g WHERE g.OrganisationsID = @DemoID AND g.gName = k.kName);

---------------------------------------------------------------------------------------------- remove the earlier demo team and its empty workbook
DECLARE @OldUsers TABLE (UsersID nvarchar(20) PRIMARY KEY);
INSERT @OldUsers SELECT UsersID FROM ACE.Users WHERE OrganisationsID = @DemoID AND uEmailAddress LIKE '%@acedemo.example';
DECLARE @OldWorkbooks TABLE (WorkbooksID nvarchar(20) PRIMARY KEY);
INSERT @OldWorkbooks
SELECT w.WorkbooksID FROM ACE.Workbooks w
WHERE  w.OrganisationsID = @DemoID AND w.WorkBookName LIKE 'ISO/IEC 27001:2022 Information Security 20%'
AND    NOT EXISTS (SELECT 1 FROM ACE.Workbooks_Assignments a WHERE a.WorkbooksID = w.WorkbooksID AND a.PlayBooks_Collection_Questions_ResponsesID IS NOT NULL);

DECLARE @PeopleGone int = (SELECT COUNT(*) FROM @OldUsers), @WorkbooksGone int = (SELECT COUNT(*) FROM @OldWorkbooks);
IF @PeopleGone > 0 OR @WorkbooksGone > 0 BEGIN
    BEGIN TRAN;
        DELETE m FROM ACE.Groups_Members m JOIN @OldUsers o ON o.UsersID = m.UsersID;
        DELETE l FROM ACE.Logins l JOIN @OldUsers o ON o.UsersID = l.UsersID;
        DELETE u FROM ACE.Users u JOIN @OldUsers o ON o.UsersID = u.UsersID;
        DELETE a FROM ACE.Workbooks_Assignments a JOIN @OldWorkbooks o ON o.WorkbooksID = a.WorkbooksID;
        DELETE w FROM ACE.Workbooks w JOIN @OldWorkbooks o ON o.WorkbooksID = w.WorkbooksID;
    COMMIT;
    PRINT CONCAT('Removed the earlier demo team (', @PeopleGone, ' people) and ', @WorkbooksGone, ' empty workbook(s).');
END
GO
