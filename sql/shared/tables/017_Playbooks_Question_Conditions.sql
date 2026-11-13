-- Table: Playbooks_Question_Conditions  v1.0  Show, hide or require a question depending on another answer
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,      -- the question affected
    [DependsOnQuestionsID] nvarchar(20) NOT NULL,
    [OperatorID] nvarchar(20) NOT NULL,                 -- ConditionOperator
    [Playbooks_Answer_OptionsID] nvarchar(20) NULL,     -- the trigger answer, or
    [Value] varchar(200) NULL,                          -- a value to compare with
    [ActionID] nvarchar(20) NOT NULL,                   -- ConditionAction: Show | Hide | Require | RequireEvidence
{@AuditColumns}
);
