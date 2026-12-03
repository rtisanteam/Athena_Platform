-- Table: Playbooks_Dimensions  v1.1  What a form measures (e.g. the 15 Change Blockers): its name, its score formula and its bands
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [DimensionKey] varchar(40) NOT NULL,                -- the same through every copy and version (questions point to it)
    [DimensionSet] nvarchar(60) NULL,                   -- a group of dimensions reported together, e.g. Blockers | Drivers
    [Name] nvarchar(150) NOT NULL,                      -- e.g. Lack of Structure
    [ShortName] nvarchar(30) NULL,                      -- for chart axes, e.g. Structure
    [DisplayOrder] int NOT NULL DEFAULT (0),
    [Description] nvarchar(2000) NULL,                  -- e.g. the summary of the blocker
    [Guidance] nvarchar(2000) NULL,                     -- e.g. the helpful response
    [ScoreFormula] nvarchar(1000) NULL,                 -- 1.1: how it scores (none = {AVG}), e.g. {RANK1} + 0.3 * {RANK2} | {SUM} | {D:CB_D01} + {D:CB_D02}
                                                        --   its questions: {SUM} {AVG} {MIN} {MAX} {COUNT}, {RANKn} (the scores ranked n), {Q:key}, {Q:key#n}
                                                        --   other dimensions: {D:key}, {DSUM:set} {DAVG:set} {DMIN:set} {DMAX:set} {DCOUNT:set}
    [MaxScore] decimal(8,2) NULL,                       -- the top of the scale, for charts (e.g. 7.2: 6 + 0.3 x 4)
    [Bands] nvarchar(500) NULL,                         -- e.g. Emerging: <= 2 | Building: <= 4 | Thriving: otherwise
    [Colour] varchar(9) NULL,                           -- e.g. #1F8A8A
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ChangedInVersion] varchar(10) NULL,
{@AuditColumns}
);
