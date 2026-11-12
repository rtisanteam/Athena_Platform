-- Table: Playbooks_Sections  v1.0  A playbook's sections, nested (e.g. A.5 Organisational controls > Access control)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [ParentSectionsID] nvarchar(20) NULL,
    [SectionKey] varchar(40) NOT NULL,                  -- stable across copies and versions (sync matches on it)
    [Code] varchar(50) NULL,                            -- A.5
    [Name] varchar(200) NOT NULL,
    [Description] nvarchar(max) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [Weighting] decimal(8,2) NOT NULL DEFAULT (1),
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ExclusionReason] varchar(1000) NULL,
    [IsLocal] bit NOT NULL DEFAULT (0),                 -- added in this playbook, not from its source
{@AuditColumns}
);
