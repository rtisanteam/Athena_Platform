-- Code: View  Playbooks_Rules_View  v1.4  A playbook's rules as people read them: kinds by name, formulas and lines with field names
CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_Rules_View AS
SELECT r.Playbooks_RulesID, r.PlaybooksID, Upload = d.Prompt, r.RuleOrder, r.RuleKey,
       Kind = {[SchemaName]}.KWName(r.RuleKindID), r.Name, r.Description, r.SourceRef,
       Requirement = {[SchemaName]}.KWName(r.RequirementID), r.AllowEmpty,
       ResultType = {[SchemaName]}.KWName(r.ResultTypeID), r.MaxLength, Mode = {[SchemaName]}.KWName(r.ModeID),
       Formula = {[SchemaName]}.Playbook_RuleText(r.PlaybooksID, r.Expression),
       KeyFields = {[SchemaName]}.Playbook_RuleText(r.PlaybooksID, r.KeyFields),
       -- a simple rule's lines, one per line: "if [Term] between 0 and 15 then 0-15 days"
       Lines = (SELECT STRING_AGG(CAST(CONCAT(
                    CASE WHEN {[SchemaName]}.KWName(l.OperatorID) = 'otherwise' THEN 'otherwise'
                         ELSE CONCAT('if ', {[SchemaName]}.Playbook_RuleText(l.PlaybooksID, l.FieldRef), ' ', kd.kDescription,
                                     CASE WHEN {[SchemaName]}.KWName(l.OperatorID) IN ('empty', 'notempty') THEN ''
                                          ELSE CONCAT(' ', COALESCE({[SchemaName]}.Playbook_RuleText(l.PlaybooksID, l.ValueRef), l.Value1),
                                                      CASE WHEN l.Value2 IS NOT NULL THEN CONCAT(' and ', l.Value2) END) END) END,
                    CASE WHEN l.RiskValue IS NOT NULL THEN CONCAT(' -> risk ', l.RiskValue) END,
                    CASE WHEN l.ResultLabel IS NOT NULL OR l.Score IS NOT NULL THEN CONCAT(' -> ', l.ResultLabel,
                         CASE WHEN l.Score IS NOT NULL THEN CONCAT(' (score ', FORMAT(l.Score, '0.##'), ', ', {[SchemaName]}.KWName(l.RiskLevelID), ')') END) END)
                    AS nvarchar(max)), CHAR(10)) WITHIN GROUP (ORDER BY l.LineOrder)
                FROM {[SchemaName]}.Playbooks_RuleLines l
                LEFT JOIN {[SchemaName]}.Keywords kd ON kd.KeywordsID = l.OperatorID
                WHERE l.Playbooks_RulesID = r.Playbooks_RulesID),
       Action = {[SchemaName]}.KWName(r.ActionID), r.Score, RiskLevel = {[SchemaName]}.KWName(r.RiskLevelID), r.RiskValue, r.IsPersonalData,
       MaxRiskValue = COALESCE((SELECT MAX(l.RiskValue) FROM {[SchemaName]}.Playbooks_RuleLines l WHERE l.Playbooks_RulesID = r.Playbooks_RulesID), r.RiskValue), r.Message,
       r.IsIncluded, IsMandatory = cast(isnull(r.IsMandatory, 0) as bit), r.ExclusionReason, r.ChangedInVersion, r.Notes_History
FROM   {[SchemaName]}.Playbooks_Rules r
JOIN   {[SchemaName]}.Playbooks_AnswerData d ON d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID;
