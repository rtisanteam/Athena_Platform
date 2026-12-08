-- Code: View  Portal_Public_Feedback  v1.0  Visitors' comments on the public pages of the signed-in organisation and those below it
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Public_Feedback AS
SELECT f.Public_FeedbackID, f.OrganisationsID, f.Name, f.Email, f.Message, f.Created, f.ReadDate,
       IsRead = CAST(CASE WHEN f.ReadDate IS NULL THEN 0 ELSE 1 END AS bit)
FROM   {[SchemaName]}.Public_Feedback f
WHERE  EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))) d
               WHERE d.OrganisationsID = f.OrganisationsID);
