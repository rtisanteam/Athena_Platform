/*  54_ACE_delete_v1_0_demo_playbooks.sql  (Athena-CE, 28 Nov 2026)

    Rab, 28 Nov 2026: "delete all 1.0" - the demo is run with the 1.1 playbooks (sql/53, docs/testing/ace-password-alignment-test.md).
    Deletes version 1.0 of Cyber Essentials, Cyber Essentials Demo, ISO/IEC 27001:2022 and Risk Register at every level
    (the Store's superseded entries, ACE-DemoClient's Library copies, TF-DemoClient's downloads) with their questions,
    answers, answer data, rules and rule lines. No workbook had been made from them. The 1.1 versions lose their link to the
    1.0 they came from (PreviousVersionID), and the deletion is written to their notes history.
    Demo data only: the Store's rule is to retire, not delete, so usage counts stay right. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Ids TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @Ids SELECT PlaybooksID FROM ACE.Playbooks
WHERE  ShortName IN (N'Cyber Essentials', N'Cyber Essentials Demo', N'ISO/IEC 27001:2022 Information Security', N'Risk Register') AND VersionMajor = 1 AND VersionMinor = 0;
IF NOT EXISTS (SELECT 1 FROM @Ids) BEGIN PRINT 'No version 1.0 left to delete.'; RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks p JOIN @Ids i ON i.ID = p.PlaybooksID WHERE ACE.KWName(p.LevelID) = 'Workbook')
   OR EXISTS (SELECT 1 FROM ACE.Playbooks p WHERE ACE.KWName(p.LevelID) = 'Workbook' AND p.SourcePlaybooksID IN (SELECT ID FROM @Ids))
BEGIN RAISERROR('A workbook was made from a 1.0 playbook: not deleted.', 16, 1); RETURN; END

DECLARE @Next TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @Next SELECT PlaybooksID FROM ACE.Playbooks WHERE PreviousVersionID IN (SELECT ID FROM @Ids) AND PlaybooksID NOT IN (SELECT ID FROM @Ids);

BEGIN TRAN;
DELETE ACE.Playbooks_RuleLines  WHERE PlaybooksID IN (SELECT ID FROM @Ids);
DELETE ACE.Playbooks_Rules      WHERE PlaybooksID IN (SELECT ID FROM @Ids);
DELETE ACE.Playbooks_AnswerData WHERE PlaybooksID IN (SELECT ID FROM @Ids);
DELETE ACE.Playbooks_Answers    WHERE PlaybooksID IN (SELECT ID FROM @Ids);
DELETE ACE.Playbooks_Questions  WHERE PlaybooksID IN (SELECT ID FROM @Ids);
UPDATE ACE.Playbooks SET PreviousVersionID = NULL, Modified = GETDATE(), ModifiedBy = 'Setup' WHERE PlaybooksID IN (SELECT ID FROM @Next);
UPDATE ACE.Playbooks SET SourcePlaybooksID = NULL WHERE SourcePlaybooksID IN (SELECT ID FROM @Ids) AND PlaybooksID NOT IN (SELECT ID FROM @Ids);
UPDATE ACE.Playbooks SET StorePlaybooksID = NULL  WHERE StorePlaybooksID IN (SELECT ID FROM @Ids) AND PlaybooksID NOT IN (SELECT ID FROM @Ids);
DELETE ACE.Playbooks WHERE PlaybooksID IN (SELECT ID FROM @Ids);
DECLARE @P nvarchar(20);
DECLARE n CURSOR LOCAL FAST_FORWARD FOR SELECT ID FROM @Next;
OPEN n; FETCH n INTO @P;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC ACE.Notes_Log 'Playbooks', @P, N'Version 1.0 deleted (demo data: the demo uses 1.1). Its link as the previous version is cleared.', NULL, 'Setup';
    FETCH n INTO @P;
END
CLOSE n; DEALLOCATE n;
COMMIT;
SELECT Deleted = (SELECT COUNT(*) FROM @Ids), Level = ACE.KWName(p.LevelID), Organisation = o.oName, p.ShortName, Version = CONCAT(p.VersionMajor, '.', p.VersionMinor),
       Status = ACE.KWName(p.PublishStatusID), Questions = (SELECT COUNT(*) FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID)
FROM   ACE.Playbooks p JOIN ACE.Organisations o ON o.OrganisationsID = p.OrganisationsID
ORDER  BY p.ShortName, p.LevelID;
