/*  19_Playbooks_permissions.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Who may run the engine's procedures from the portal (Session_Check reads Security_Permissions):
        Any = signed in, read only allowed | Write = can edit | OrgAdmin = Org Admins (and Full access) | PortalAdmin | Deny
    Internal procedures (Playbook_CopyContent, Playbook_CopyInternal, Workbook_AddQuestions, Workbook_Recount,
    CodeStore_InstallTable) have no row, so the portal is refused. Rows are replaced on each run.
*/
SET NOCOUNT ON;
DELETE {[SchemaName]}.Security_Permissions
WHERE  ProcName IN ('Playbook_Manage', 'Playbook_Edit', 'Workbook_Create', 'Workbook_Sync', 'Workbook_Question', 'Workbook_Answer', 'Workbook_Review', 'Workbook_Evidence')
   OR (ProcName = 'Notes_Save' AND Command IN ('Playbooks', 'Playbooks_Sections', 'Playbooks_Questions', 'Playbooks_Answer_Options', 'Playbooks_Question_RACI',
                                               'Playbooks_Question_Categories', 'Playbooks_Question_Conditions', 'Playbooks_Question_Reports', 'Reports',
                                               'Workbooks_Questions', 'Workbooks_Answer_Options', 'Workbooks_Response_Values', 'Workbooks_RACI',
                                               'Workbooks_Evidence', 'Workbooks_Evidence_Findings', 'Workbooks_Reviews'));
INSERT INTO {[SchemaName]}.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('Playbook_Manage',   '*',             'OrgAdmin', 'Download, copy, version, release, retire, publish, upgrade', GETDATE(), 'System'),
       ('Playbook_Edit',     '*',             'OrgAdmin', 'Change a playbook that is not in use (the playlist too)',    GETDATE(), 'System'),
       ('Workbook_Create',   'CREATE',        'OrgAdmin', 'Push a playbook into a workbook',                            GETDATE(), 'System'),
       ('Workbook_Sync',     'PREVIEW',       'Write',    'See what a sync would change',                               GETDATE(), 'System'),
       ('Workbook_Sync',     'APPLY',         'OrgAdmin', 'Sync a workbook with its playbook',                          GETDATE(), 'System'),
       ('Workbook_Question', 'ADD',           'Write',    'A workbook''s own question (e.g. a new risk)',               GETDATE(), 'System'),
       ('Workbook_Question', 'UPDATE',        'Write',    'Change a workbook''s own question',                          GETDATE(), 'System'),
       ('Workbook_Question', 'DELETE',        'OrgAdmin', 'Delete a workbook''s own question',                          GETDATE(), 'System'),
       ('Workbook_Question', 'SETAPPLICABLE', 'OrgAdmin', 'Mark a question applicable or not',                          GETDATE(), 'System'),
       ('Workbook_Answer',   'ANSWER',        'Write',    'Answer a question',                                          GETDATE(), 'System'),
       ('Workbook_Answer',   'CLEAR',         'Write',    'Clear an answer',                                            GETDATE(), 'System'),
       ('Workbook_Answer',   'REVIEW',        'OrgAdmin', 'Accept an answer or send it back',                           GETDATE(), 'System'),
       ('Workbook_Review',   'REVIEW',        'Write',    'Record a review (e.g. of a risk)',                           GETDATE(), 'System'),
       ('Workbook_Evidence', 'ADD',           'Write',    'Upload evidence',                                            GETDATE(), 'System'),
       ('Workbook_Evidence', 'VALIDATE',      'OrgAdmin', 'Accept or reject evidence',                                  GETDATE(), 'System'),
       ('Workbook_Evidence', 'FINDINGS',      'Deny',     'Written by the system (analysis, Data Harvester)',           GETDATE(), 'System'),
       ('Notes_Save',        'Workbooks_Questions',         'Write', 'Notes on a workbook question',              GETDATE(), 'System'),
       ('Notes_Save',        'Workbooks_Evidence',          'Write', 'Notes on evidence',                         GETDATE(), 'System'),
       ('Notes_Save',        'Workbooks_Reviews',           'Write', 'Notes on a review',                         GETDATE(), 'System'),
       ('Notes_Save',        'Workbooks_RACI',              'Write', 'Notes on an assignment',                    GETDATE(), 'System'),
       ('Notes_Save',        'Workbooks_Response_Values',   'Write', 'Notes on an answer value',                  GETDATE(), 'System');
-- every other table's notes fall under Notes_Save '*' (Org Admins)
PRINT CONCAT('Playbook engine permissions: ', @@ROWCOUNT);
GO
