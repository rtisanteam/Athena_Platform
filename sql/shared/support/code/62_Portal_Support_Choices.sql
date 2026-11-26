-- Code: View  Portal_Support_Choices  v1.0  The support dropdowns (SupportType, Support<Type>, SupportStatus) from keywords, in order
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Support_Choices AS
SELECT Category = k.kCategoryName, Value = k.kName, Label = COALESCE(NULLIF(k.kDescription, ''), k.kName), SortOrder = k.kOrder
FROM   {[SchemaName]}.Keywords k
JOIN   {[SchemaName]}.Keywords rs ON rs.KeywordsID = k.StatusID AND rs.kName = 'Active'
WHERE  k.OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System')
AND    k.kCategoryName LIKE 'Support%'
AND    SESSION_CONTEXT(N'{[SchemaName]}.OrgID') IS NOT NULL;
