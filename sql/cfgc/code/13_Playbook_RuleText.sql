-- Code: Function  Playbook_RuleText  v1.0  A stored formula as people see it: {R:key} and {A:key} shown as [current name]
CREATE OR ALTER FUNCTION {[SchemaName]}.Playbook_RuleText (@inPlaybookID nvarchar(20), @inText nvarchar(max))
RETURNS nvarchar(max)
AS
--[Purpose : formulas are stored with the stable keys of the fields they use ({R:INVDATE} a rule, {A:DATADATE} an answer
--[          data item), so renaming a field never breaks them. This shows them with each field's current name:
--[          datediff(day, {R:INVDATE}, {R:DUEDATE})  ->  datediff(day, [Invoice date], [Due date])
--[1.0              23/11/26    Rab / Claude    Initial release; answer data by its Name; {S:PASSEDPCT}
BEGIN
    IF @inText IS NULL OR CHARINDEX('{', @inText) = 0 RETURN @inText;
    SELECT @inText = REPLACE(@inText, CONCAT('{R:', r.RuleKey, '}'), CONCAT('[', r.Name, ']'))
    FROM   {[SchemaName]}.Playbooks_Rules r WHERE r.PlaybooksID = @inPlaybookID;
    SELECT @inText = REPLACE(@inText, CONCAT('{A:', d.DataKey, '}'), CONCAT('[', COALESCE(NULLIF(d.Name, ''), d.DataKey), ']'))
    FROM   {[SchemaName]}.Playbooks_AnswerData d WHERE d.PlaybooksID = @inPlaybookID;
    -- what the import works out for the whole file
    SET @inText = REPLACE(@inText, '{S:PASSEDPCT}', '[% rows passed]');
    RETURN @inText;
END
