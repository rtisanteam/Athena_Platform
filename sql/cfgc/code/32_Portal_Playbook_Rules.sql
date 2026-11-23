-- Code: View  Portal_Playbook_Rules  v1.0  A visible playbook's rules as people read them (field names, not keys)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbook_Rules AS
SELECT r.*
FROM   {[SchemaName]}.Playbooks_Rules_View r
JOIN   {[SchemaName]}.Portal_Playbooks p ON p.PlaybooksID = r.PlaybooksID;
