/*  27_CFG_file_storage.sql  (CFGC 6.11.13.003 - uploads into the SharePoint folder, through its OneDrive sync)

    Until the app registration exists (the Graph connection), CFGC writes uploaded files into the SharePoint folder
    through the copy OneDrive keeps in step on this server. The portal runs as the Windows user who syncs the library,
    so a file saved there appears in SharePoint a moment later.
        SharePoint.SyncFolder           the synced CFG_App folder on this server
        CFG.Portal_File_Storage         where uploads go: the switch and the synced folder, for any signed-in user (no
                                        secrets); the portal falls back to its own folder when it is off or not found
    Safe to run again; existing values are kept.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
IF NOT EXISTS (SELECT 1 FROM CFG.App_Settings WHERE SettingKey = 'SharePoint.SyncFolder')
    INSERT INTO CFG.App_Settings (StatusID, OrganisationsID, Area, SettingKey, Label, Description, ValueType, Value, SortOrder, Created, CreatedBy)
    VALUES (CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), CFG.AdminOrgID(), 'File storage (SharePoint)', 'SharePoint.SyncFolder',
            'Synced folder on this server',
            'Until the app registration is set up: the CFG_App folder as OneDrive syncs it on this server (e.g. C:\Users\<user>\Rtisan Ltd\Rtisan Application Hub - Rtisan_App_Hub\CFG_App). Uploads are saved in its Uploads folder and OneDrive copies them to SharePoint.',
            'Text', NULL, 55, GETDATE(), 'Setup');
UPDATE CFG.App_Settings
SET    Description = 'When Yes, uploaded files are kept in the SharePoint folder (for now through the synced folder below) instead of on this server. If the folder cannot be reached, files stay on this server.'
WHERE  SettingKey = 'SharePoint.Enabled' AND Description NOT LIKE '%synced folder%';
GO
CREATE OR ALTER VIEW CFG.Portal_File_Storage AS
--[1.0  13/11/26  Rab / Claude  where the portal saves uploads; readable by any signed-in user, holds no secrets
SELECT UseSharePoint = CAST(CASE WHEN MAX(CASE WHEN SettingKey = 'SharePoint.Enabled' THEN Value END) = 'Yes' THEN 1 ELSE 0 END AS bit),
       SyncFolder    = MAX(CASE WHEN SettingKey = 'SharePoint.SyncFolder' THEN Value END)
FROM   CFG.App_Settings
WHERE  SettingKey IN ('SharePoint.Enabled', 'SharePoint.SyncFolder')
AND    SESSION_CONTEXT(N'CFG.UserID') IS NOT NULL;
GO
SELECT * FROM CFG.App_Settings WHERE SettingKey LIKE 'SharePoint.%' ORDER BY SortOrder;
GO
