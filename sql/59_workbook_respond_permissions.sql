/*  59_workbook_respond_permissions.sql  (Athena-CE, QwikWins, 1 Dec 2026)

    Rab, 1 Dec 2026: answering a question in an Athena-CE workbook failed with "Workbook_Respond ANSWER is not available
    from the portal." Only CFG had Workbook_Respond ANSWER and VALUE; sql/55 gave ACE (and QWS) FILE alone, and the demo
    answers had been written directly, so nobody met it. Copies CFG's rows (Write: anyone who may edit the organisation)
    to every other schema that lacks them. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
INSERT #S#.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
SELECT c.ProcName, c.Command, c.Requirement, c.Notes, GETDATE(), ''System''
FROM   CFG.Security_Permissions c
WHERE  c.ProcName = ''Workbook_Respond''
AND    NOT EXISTS (SELECT 1 FROM #S#.Security_Permissions t WHERE t.ProcName = c.ProcName AND t.Command = c.Command);', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT 'ACE' s, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName = 'Workbook_Respond'
UNION ALL SELECT 'QWS', Command, Requirement FROM QWS.Security_Permissions WHERE ProcName = 'Workbook_Respond';
