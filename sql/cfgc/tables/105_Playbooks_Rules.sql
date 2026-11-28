-- Table: Playbooks_Rules  v2.3  Under an upload: the fields the file holds, the checks, calculations, bands and score
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [Playbooks_AnswerDataID] nvarchar(20) NOT NULL,     -- the Upload item the rules apply to
    [RuleKey] varchar(40) NOT NULL,                     -- stable; formulas store it ({R:key}) so a renamed field never breaks them
    [RuleOrder] int NOT NULL DEFAULT (0),               -- the order rules run in (a formula may use rules before it)
    [RuleKindID] nvarchar(20) NOT NULL,                 -- RuleKind: Field | Check | Duplicate | Calculation | Band | Score
    [Name] nvarchar(100) NOT NULL,                      -- unique in the playbook: what the dropdown shows, e.g. Invoice date
    [Description] nvarchar(1000) NULL,
    [SourceRef] varchar(20) NULL,                       -- where it comes from, e.g. the scope requirement's item
    [RequirementID] nvarchar(20) NULL,                  -- Field: FieldRequirement Must | Nice
    [AllowEmpty] bit NOT NULL DEFAULT (0),              -- Field: the column must be there, a value may be blank (e.g. payment date)
    [Aliases] nvarchar(1000) NULL,                      -- not used (24 Nov 2026): a client's own headings are kept in its column map, not the playbook
    [ResultTypeID] nvarchar(20) NULL,                   -- ResultType: Number | WholeNumber | Date | Text | YesNo
    [MaxLength] int NULL,                               -- Field / Calculation text: longest value kept
    [ModeID] nvarchar(20) NULL,                         -- RuleMode: Simple (lines) | Advanced (Expression)
    [Expression] nvarchar(max) NULL,                    -- Advanced: the formula, with {R:key} for rules and {A:key} for answer data
    [KeyFields] nvarchar(1000) NULL,                    -- Duplicate: the key fields, as {R:key}|{R:key}
    [ActionID] nvarchar(20) NULL,                       -- Check / Duplicate: RuleAction Reject | Warn
    [Score] decimal(8,2) NULL,                          -- Check: what a row failing it scores
    [RiskLevelID] nvarchar(20) NULL,                    -- Check: RiskLevel of a row failing it
    [RiskValue] int NULL,                               -- Check: the risk value (0-100, higher is worse) of a failing row, when its lines set none
    [Message] nvarchar(500) NULL,                       -- Check: what the row shows
    [IsIncluded] bit NOT NULL DEFAULT (1),              -- included or excluded (in a Library, or a workbook not started yet)
    [IsMandatory] bit NOT NULL DEFAULT (0),             -- Must have in the scope document: it can never be excluded
    [ExclusionReason] nvarchar(500) NULL,
    [IsPersonalData] bit NOT NULL DEFAULT (0),          -- Field: personal data (e.g. a user name) - administrators see it, everyone else sees it anonymised (v2.3)
    [ChangedInVersion] varchar(10) NULL,
{@AuditColumns}
);
