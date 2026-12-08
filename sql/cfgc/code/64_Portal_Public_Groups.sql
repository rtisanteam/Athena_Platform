-- Code: View  Portal_Public_Groups  v1.0  The group introductions on the public pages of the signed-in organisation and those below it
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Public_Groups AS
-- Rab, 5 Dec 2026: what each group of offers is about, shown on the page when a visitor picks the group (Public_Manage GROUPSAVE)
SELECT g.Public_GroupsID, g.OrganisationsID, g.GroupName, g.Intro
FROM   {[SchemaName]}.Public_Groups g
WHERE  g.StatusID = {[SchemaName]}.KW('RecordState', 'Active')
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))) d
               WHERE d.OrganisationsID = g.OrganisationsID);
