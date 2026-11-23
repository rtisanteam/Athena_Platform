-- Code: View  Portal_Store_Usage  v1.0  Who downloaded the signed-in organisation's Store entries, and how many workbooks each runs
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Store_Usage AS
-- the publisher sees its own entries' usage (organisations and counts, never their answers or results); the Store's own
-- organisation sees every entry's
SELECT u.*
FROM   {[SchemaName]}.Playbooks_Usage u
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)), StoreOwner = {[SchemaName]}.Store_OwnerID()) s
WHERE  u.PublisherOrganisationsID = s.OrgID OR s.StoreOwner = s.OrgID;
