-- Table: Playbooks  v1.0  A playbook version: a library entry (the store) or a playbook in an organisation's collection
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [KindID] nvarchar(20) NOT NULL,                     -- PlaybookKind: Library | Collection
    [Name] varchar(200) NOT NULL,
    [Title] varchar(200) NULL,                          -- a collection playbook's own name, e.g. Playbook for quick checks
    [Description] nvarchar(max) NULL,
    [StandardName] varchar(100) NULL,                   -- ISO/IEC 27001
    [StandardVersion] varchar(50) NULL,                 -- 2022
    [Version] varchar(20) NOT NULL DEFAULT (`1.0`),
    [StateID] nvarchar(20) NOT NULL,                    -- PlaybookState: Draft | Published | Superseded | Retired
    [PreviousVersionID] nvarchar(20) NULL,              -- the version this one replaces
    [SourcePlaybooksID] nvarchar(20) NULL,              -- copied from (library entry or another collection playbook)
    [OriginPlaybooksID] nvarchar(20) NULL,              -- the library entry first downloaded from; empty = the organisation's own
    [PublisherOrganisationsID] nvarchar(20) NULL,       -- library: who made it available
    [PublisherName] varchar(200) NULL,
    [PublishedFromPlaybooksID] nvarchar(20) NULL,       -- library entry published from a collection playbook
    [ValidFrom] date NULL,
    [ValidTo] date NULL,
{@AuditColumns}
);
