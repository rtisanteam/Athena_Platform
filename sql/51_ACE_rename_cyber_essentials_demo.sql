/*  51_ACE_rename_cyber_essentials_demo.sql  (Athena-CE, 24 Nov 2026)

    The readiness check is renamed "Cyber Essentials Demo" in every copy (AthenaCE's Library, the Store entry and the
    clients' Libraries and workbooks), making room for a full Cyber Essentials playbook. Every copy keeps the same name,
    as new versions and workbook moves match on it. Logged in each copy's notes history. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Old nvarchar(80) = N'Cyber Essentials Readiness Check', @New nvarchar(80) = N'Cyber Essentials Demo', @ID nvarchar(20);
DECLARE @Ids TABLE (ID nvarchar(20));
BEGIN TRAN;
UPDATE ACE.Playbooks SET ShortName = @New, Modified = GETDATE(), ModifiedBy = 'Setup'
OUTPUT inserted.PlaybooksID INTO @Ids
WHERE  ShortName = @Old;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT ID FROM @Ids;
OPEN c; FETCH c INTO @ID;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC ACE.Notes_Log 'Playbooks', @ID, N'Renamed from "Cyber Essentials Readiness Check" to "Cyber Essentials Demo" (a full Cyber Essentials playbook is added alongside).', NULL, 'Setup';
    FETCH c INTO @ID;
END
CLOSE c; DEALLOCATE c;
COMMIT;
DECLARE @n int = (SELECT COUNT(*) FROM @Ids); PRINT CONCAT(@n, ' playbook(s) renamed.');
