-- Table: Playbooks_Maps  v1.0  How the requirements of two standards relate (ISO 27001 A.8.5 covers NIST SP 800-171 3.5.3, partly)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [FromStandard] nvarchar(80) NOT NULL,               -- the playbook name (ShortName), e.g. ISO/IEC 27001:2022 Information Security
    [FromKey] varchar(40) NOT NULL,                     -- its QuestionKey, e.g. ISO27001:A.8.5
    [ToStandard] nvarchar(80) NOT NULL,                 -- e.g. NIST SP 800-171
    [ToKey] varchar(40) NOT NULL,                       -- e.g. NIST171:3.5.3
    [Strength] varchar(10) NOT NULL DEFAULT (`Partial`), -- Full: the same requirement | Partial: covers part of it
    [Note] nvarchar(500) NULL,
{@AuditColumns}
);
