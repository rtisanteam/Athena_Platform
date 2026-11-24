/*  01_CFGC_keywords.sql  (CFGC restructure: the lists the new playbook engine uses)
    A {[SchemaName]} template, installed in CFGC and ACE. In CFGC keywords are shared with CFG (a synonym), so these are new categories that do not clash with the old
    engine's (its PlaybookKind "Library" meant what is now the Store). Reused as they are: RiskLevel, ResponseStatus,
    RecordState. kName is what the code compares; kDescription is what people see. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = {[SchemaName]}.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @kw TABLE (Cat nvarchar(100), Name nvarchar(100), Descr nvarchar(100), Ord int, Field nvarchar(200));
INSERT @kw VALUES
    -- where a playbook is
    ('PlaybookLevel', 'Store',    'In the Store, offered to the community',                 1, 'Playbooks.LevelID'),
    ('PlaybookLevel', 'Library',  'In an organisation''s Library',                          2, 'Playbooks.LevelID'),
    ('PlaybookLevel', 'Workbook', 'A workbook: the playbook in use',                        3, 'Playbooks.LevelID'),
    -- what a downloading organisation may do (chosen when it is submitted to the Store)
    ('PlaybookType', 'Configure',  'Configure only: include, exclude, set values',  1, 'Playbooks.PlaybookTypeID'),
    ('PlaybookType', 'Customise',  'Customise: a copy to change freely',          2, 'Playbooks.PlaybookTypeID'),
    ('PlaybookType', 'ComingSoon', 'Coming soon: a trailer',          3, 'Playbooks.PlaybookTypeID'),
    -- the life of a playbook in the Library and the Store
    ('PublishStatus', 'Draft',     'Draft: being written',                                  1, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'Submitted', 'Submitted, waiting for review',            2, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'Rejected',  'Rejected (see the reason)',                3, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'Published', 'Published, available to download',                     4, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'OnHold',    'On hold: not downloadable for now',            5, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'Superseded','Superseded by a newer version', 6, 'Playbooks.PublishStatusID'),
    ('PublishStatus', 'Retired',   'Retired',                                               7, 'Playbooks.PublishStatusID'),
    -- what an answer asks for next
    ('ResponseType', 'Date',     'A date',                                                  1, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'Upload',   'Upload a file',                                           2, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'Choice',   'Choose one of the options',                               7, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'Text',     'Short text',                                              3, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'TextLong', 'Long text',                                               4, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'Number',   'A number',                                                5, 'Playbooks_AnswerData.ResponseTypeID'),
    ('ResponseType', 'Link',     'A link (e.g. to a template)',                             6, 'Playbooks_AnswerData.ResponseTypeID'),
    -- the rules under an upload
    ('RuleKind', 'Field',       'A field the file must hold',                               1, 'Playbooks_Rules.RuleKindID'),
    ('RuleKind', 'Check',       'A check on each row (reject or warn)',                      2, 'Playbooks_Rules.RuleKindID'),
    ('RuleKind', 'Duplicate',   'A duplicate check on key fields',                   3, 'Playbooks_Rules.RuleKindID'),
    ('RuleKind', 'Calculation', 'A calculated field',                 4, 'Playbooks_Rules.RuleKindID'),
    ('RuleKind', 'Band',        'Bands: a value into named bands',    5, 'Playbooks_Rules.RuleKindID'),
    ('RuleKind', 'Score',       'The file''s score and risk',                               6, 'Playbooks_Rules.RuleKindID'),
    ('RuleMode', 'Simple',      'Simple: field, comparison, value',                         1, 'Playbooks_Rules.ModeID'),
    ('RuleMode', 'Advanced',    'Advanced: a formula',                                      2, 'Playbooks_Rules.ModeID'),
    ('FieldRequirement', 'Must', 'Must have',                                               1, 'Playbooks_Rules.RequirementID'),
    ('FieldRequirement', 'Nice', 'Nice to have',                                            2, 'Playbooks_Rules.RequirementID'),
    ('ResultType', 'Number',      'Number',                                                 1, 'Playbooks_Rules.ResultTypeID'),
    ('ResultType', 'WholeNumber', 'Whole number',                                           2, 'Playbooks_Rules.ResultTypeID'),
    ('ResultType', 'Date',        'Date',                                                   3, 'Playbooks_Rules.ResultTypeID'),
    ('ResultType', 'Text',        'Text',                                                   4, 'Playbooks_Rules.ResultTypeID'),
    ('ResultType', 'YesNo',       'Yes / No',                                               5, 'Playbooks_Rules.ResultTypeID'),
    ('RuleAction', 'Reject', 'Reject the row (kept out)',                       1, 'Playbooks_Rules.ActionID'),
    ('RuleAction', 'Warn',   'Warn (kept and flagged)',                          2, 'Playbooks_Rules.ActionID'),
    ('Comparison', 'lt',        'less than / before',                                       1, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'le',        'at most / on or before',                                   2, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'eq',        'equal to',                                                 3, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'ne',        'not equal to',                                             4, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'ge',        'at least / on or after',                                   5, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'gt',        'greater than / after',                                     6, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'between',   'between (inclusive)',                                      7, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'empty',     'is empty (or unreadable)',                                 8, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'notempty',  'is not empty',                                             9, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'in',        'in the list (comma separated)',                           10, 'Playbooks_RuleLines.OperatorID'),
    ('Comparison', 'otherwise', 'anything else',                                           11, 'Playbooks_RuleLines.OperatorID'),
    -- why a question is asked: what the standard behind it requires (paraphrased, never quoted)
    ('RequirementBasis', 'Explicit',     'Explicit requirement',                                1, 'Playbooks_Questions.RequirementBasisID'),
    ('RequirementBasis', 'Implied',      'Implied requirement',                                 2, 'Playbooks_Questions.RequirementBasisID'),
    ('RequirementBasis', 'GoodPractice', 'Good practice',                                       3, 'Playbooks_Questions.RequirementBasisID');
UPDATE k SET kDescription = w.Descr, kOrder = w.Ord, kFieldName = w.Field, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   {[SchemaName]}.Keywords k JOIN @kw w ON w.Cat = k.kCategoryName AND w.Name = k.kName
WHERE  k.OrganisationsID = @Sys AND (ISNULL(k.kDescription, '') <> w.Descr OR ISNULL(k.kOrder, 0) <> w.Ord);
INSERT INTO {[SchemaName]}.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, w.Field, w.Cat, w.Name, w.Descr, w.Ord, GETDATE(), 'Setup'
FROM   @kw w
WHERE  NOT EXISTS (SELECT 1 FROM {[SchemaName]}.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = w.Cat AND x.kName = w.Name);
PRINT CONCAT('Keywords added: ', @@ROWCOUNT);
