/*  AthenaCE - create the AthenaCE organisation (library publisher) and move ownership of the
    ISO/IEC 27001:2022 v1.0 library playbook from /System to /AthenaCE.
    Runs in every schema (premium schemas have their own library, published by AthenaCE).
    The demo client ACE-DemoClient (formerly ACEDemo) is created by the demo step (90_ACE_demo_data.sql), so it only exists in ACE.
    Address and postcode are placeholders ('TBC') - they are NOT NULL and part of the primary key.
    oTypeID holds the OrgType KeywordsID (Admin / Customer). Safe to re-run.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Active   varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Admin    varchar(20) = ACE.GETKeywordID('GETID', '/System', 'OrgType',     'Admin'),
        @Customer varchar(20) = ACE.GETKeywordID('GETID', '/System', 'OrgType',     'Customer'),
        @SystemID varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @OwnerID  varchar(20),
        @LibID    varchar(20),
        @Now      datetime    = GETDATE();

BEGIN TRAN;

IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'AthenaCE')
    INSERT INTO ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry, oNotes, Created, CreatedBy)
    VALUES (@Active, 'AthenaCE', 'ACE', @Admin, 'TBC', 'TBC', 'United Kingdom',
            'Publisher and owner of the shared Playbook Library.', @Now, 'System');

SET @OwnerID = ACE.GETOrganisationID('GETID', '/AthenaCE');

SELECT @LibID = Playbooks_LibraryID
FROM   ACE.Playbooks_Library
WHERE  pbName = 'ISO/IEC 27001:2022 Information Security' AND pbVersion = '1.0'
AND    OrganisationsID IN (@SystemID, @OwnerID);

IF @LibID IS NULL BEGIN
    -- fresh database: the playbook is loaded later (02) straight into /AthenaCE, so there is nothing to move
    COMMIT;
    PRINT 'ISO 27001 library playbook not loaded yet - organisations created, nothing to transfer.';
    SELECT OrganisationsID, oName, oTypeID, oSchemaName FROM ACE.Organisations ORDER BY ID;
    RETURN;
END

UPDATE ACE.Playbooks_Library
SET    OrganisationsID = @OwnerID, Modified = @Now, ModifiedBy = 'System'
WHERE  Playbooks_LibraryID = @LibID AND OrganisationsID <> @OwnerID;

UPDATE c
SET    OrganisationsID = @OwnerID, Modified = @Now, ModifiedBy = 'System'
FROM   ACE.PlayBooks_Library_Questions_Categories c
JOIN   ACE.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = c.PlayBooks_Library_QuestionsID
WHERE  q.Playbooks_LibraryID = @LibID AND c.OrganisationsID <> @OwnerID;

UPDATE w
SET    OrganisationsID = @OwnerID, Modified = @Now, ModifiedBy = 'System'
FROM   ACE.PlayBooks_Library_Questions_Workflows w
JOIN   ACE.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = w.PlayBooks_Library_QuestionsID
WHERE  q.Playbooks_LibraryID = @LibID AND w.OrganisationsID <> @OwnerID;

COMMIT;

SELECT OrganisationsID, oName, oTypeID, oSchemaName FROM ACE.Organisations ORDER BY ID;
SELECT Playbooks_LibraryID, Owner = ACE.GETOrganisationID('GETNAME', OrganisationsID), pbName, pbVersion
FROM   ACE.Playbooks_Library WHERE Playbooks_LibraryID = @LibID;
