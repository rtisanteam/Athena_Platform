-- Table: Public_Groups  v1.0  A group of offers on a public page (the dropdown): its introduction, shown when a visitor picks it (OrganisationsID = the page's organisation)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [GroupName] nvarchar(60) NOT NULL,                  -- as on Public_Workbooks.GroupName, e.g. Change Blockers
    [Intro] nvarchar(max) NULL,                         -- what the group is about (blank lines make paragraphs)
{@AuditColumns}
);
