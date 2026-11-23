-- Code: View  Portal_Store_Submissions  v1.0  Submissions to the Store and their decisions: the publisher's own, or all for the Store's organisation
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Store_Submissions AS
SELECT u.*
FROM   {[SchemaName]}.Playbooks_Submissions u
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)), StoreOwner = {[SchemaName]}.Store_OwnerID()) s
WHERE  u.PublisherOrganisationsID = s.OrgID OR s.StoreOwner = s.OrgID;
