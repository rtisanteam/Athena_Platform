/*  77_public_offers.sql  (Athena-CE, CFGC and QwikWins, 5 Dec 2026)

    Rab, 5 Dec 2026 (docs/public-offer-design.md, phase 1): public pages. The portal's permissions:
      Public_Visit   *  Public     a visitor who is not signed in: the page, its offers, registering, signing in, comments
      Public_Manage  *  OrgAdmin   the page's settings and the workbooks offered (its administrators)
    Run by 77_public_offers.ps1 after the tables and procedures. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Public_Visit') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Public_Visit'', ''*'', ''Public'', ''A visitor to a public page (not signed in): the page, its offers, registering, signing in, comments''),
              (''Public_Manage'', ''*'', ''OrgAdmin'', ''An organisation''''s public page and the workbooks it offers'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT 'ACE' s, ProcName, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName LIKE 'Public[_]%'
UNION ALL SELECT 'CFG', ProcName, Command, Requirement FROM CFG.Security_Permissions WHERE ProcName LIKE 'Public[_]%'
UNION ALL SELECT 'QWS', ProcName, Command, Requirement FROM QWS.Security_Permissions WHERE ProcName LIKE 'Public[_]%';
