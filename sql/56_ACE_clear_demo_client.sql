/*  56_ACE_clear_demo_client.sql  (Athena-CE, 1 Dec 2026)

    Rab, 1 Dec 2026: "clear all the playbooks and workbooks from ACE-DemoClient" (everything, including the Library
    playbooks the Store entries were published from: the Store entries stay downloadable, their link to their source is
    cleared). Deletes, for ACE-DemoClient only:
        its playbooks at every level (Library, Workbook) with their questions, answers, answer data, rules and rule lines
        its data sets with their tables, uploads and history (Data_Check DELETE does the tables: the same steps, for any data set)
        its workbooks on the previous engine (Workbooks and their questions, answer options, values, RACI, evidence, reviews)
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'ACE-DemoClient');
IF @Org IS NULL BEGIN RAISERROR('ACE-DemoClient was not found.', 16, 1); RETURN; END

DECLARE @P TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @P SELECT PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org;
DECLARE @W TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @W SELECT WorkbooksID FROM ACE.Workbooks WHERE OrganisationsID = @Org;
DECLARE @Q TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @Q SELECT Workbooks_QuestionsID FROM ACE.Workbooks_Questions WHERE WorkbooksID IN (SELECT ID FROM @W);

-- the organisation's data sets: tables, uploads, history (none today; kept for when the demo has run)
DECLARE @Owner varchar(50), @Type varchar(70), @Name sysname, @Kind char(2), @sql nvarchar(max);
DECLARE ds CURSOR LOCAL FAST_FORWARD FOR SELECT ReportOwner, ReportType FROM ACE.Data_Sets WHERE OrganisationsID = @Org;
OPEN ds; FETCH ds INTO @Owner, @Type;
WHILE @@FETCH_STATUS = 0 BEGIN
    DECLARE o CURSOR LOCAL FAST_FORWARD FOR
        SELECT name, type FROM sys.objects WHERE schema_id = SCHEMA_ID('ACE') AND type IN ('U', 'V')
        AND (name LIKE CONCAT('%[_]', @Owner, '[_]', REPLACE(@Type, '_', '[_]')) OR name LIKE CONCAT('%[_]', @Owner, '[_]', REPLACE(@Type, '_', '[_]'), '[_]%'))
        ORDER BY CASE type WHEN 'V' THEN 0 ELSE 1 END;
    OPEN o; FETCH o INTO @Name, @Kind;
    WHILE @@FETCH_STATUS = 0 BEGIN
        SET @sql = CONCAT(CASE @Kind WHEN 'V' THEN 'DROP VIEW ' ELSE 'DROP TABLE ' END, 'ACE.', QUOTENAME(@Name)); EXEC (@sql);
        FETCH o INTO @Name, @Kind;
    END
    CLOSE o; DEALLOCATE o;
    DELETE e FROM ACE.Data_Upload_Events e JOIN ACE.Data_Uploads u ON u.Data_UploadsID = e.Data_UploadsID WHERE u.ReportOwner = @Owner AND u.ReportType = @Type;
    DELETE c FROM ACE.Data_Upload_Columns c JOIN ACE.Data_Uploads u ON u.Data_UploadsID = c.Data_UploadsID WHERE u.ReportOwner = @Owner AND u.ReportType = @Type;
    DELETE ACE.Data_Uploads WHERE ReportOwner = @Owner AND ReportType = @Type;
    DELETE ACE.Data_Row_Overrides WHERE ReportOwner = @Owner AND ReportType = @Type;
    DELETE ACE.Data_Rule_Overrides WHERE ReportOwner = @Owner AND ReportType = @Type;
    DELETE ACE.DHS_ConfigDataColumnMap WHERE ReportOwner = @Owner AND ReportType = @Type;
    DELETE ACE.DHS_LogValidation WHERE ReportType = @Type;
    DELETE ACE.DHS_LogDataProcessing WHERE ReportType = @Type;
    FETCH ds INTO @Owner, @Type;
END
CLOSE ds; DEALLOCATE ds;

BEGIN TRAN;
DELETE ACE.Data_Sets WHERE OrganisationsID = @Org;
-- the playbooks
DELETE ACE.Playbooks_RuleLines  WHERE PlaybooksID IN (SELECT ID FROM @P);
DELETE ACE.Playbooks_Rules      WHERE PlaybooksID IN (SELECT ID FROM @P);
DELETE ACE.Playbooks_AnswerData WHERE PlaybooksID IN (SELECT ID FROM @P);
DELETE ACE.Playbooks_Answers    WHERE PlaybooksID IN (SELECT ID FROM @P);
DELETE ACE.Playbooks_Questions  WHERE PlaybooksID IN (SELECT ID FROM @P);
UPDATE ACE.Playbooks SET SourcePlaybooksID = NULL WHERE SourcePlaybooksID IN (SELECT ID FROM @P) AND PlaybooksID NOT IN (SELECT ID FROM @P);
UPDATE ACE.Playbooks SET PreviousVersionID = NULL WHERE PreviousVersionID IN (SELECT ID FROM @P) AND PlaybooksID NOT IN (SELECT ID FROM @P);
UPDATE ACE.Playbooks SET StorePlaybooksID = NULL  WHERE StorePlaybooksID IN (SELECT ID FROM @P) AND PlaybooksID NOT IN (SELECT ID FROM @P);
DELETE ACE.Playbooks WHERE PlaybooksID IN (SELECT ID FROM @P);
-- the workbooks on the previous engine
DELETE ACE.Workbooks_Answer_Options   WHERE Workbooks_QuestionsID IN (SELECT ID FROM @Q);
DELETE ACE.Workbooks_Response_Values  WHERE Workbooks_QuestionsID IN (SELECT ID FROM @Q);
DELETE ACE.Workbooks_RACI             WHERE Workbooks_QuestionsID IN (SELECT ID FROM @Q);
DELETE ACE.Workbooks_Evidence         WHERE WorkbooksID IN (SELECT ID FROM @W);
DELETE ACE.Workbooks_Reviews          WHERE WorkbooksID IN (SELECT ID FROM @W);
DELETE ACE.Workbooks_Questions        WHERE WorkbooksID IN (SELECT ID FROM @W);
DELETE ACE.Workbooks                  WHERE WorkbooksID IN (SELECT ID FROM @W);
COMMIT;
EXEC ACE.Data_Rows_View_Build;
SELECT PlaybooksDeleted = (SELECT COUNT(*) FROM @P), OldWorkbooksDeleted = (SELECT COUNT(*) FROM @W),
       PlaybooksLeft = (SELECT COUNT(*) FROM ACE.Playbooks WHERE OrganisationsID = @Org),
       StoreEntries = (SELECT COUNT(*) FROM ACE.Playbooks WHERE ACE.KWName(LevelID) = 'Store' AND ACE.KWName(PublishStatusID) = 'Published');
