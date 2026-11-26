/*  01_Support_keywords.sql  (Help & support: the dropdown lists, 26 Nov 2026)

    A {[SchemaName]} template, installed in every product schema (ACE, CFG, QWS) by build_support.ps1. Every list on the
    Get Help form and the ticket page comes from these keywords, so they can be changed without a release:
        SupportType       what is being raised: Feedback | Issue
        Support<Type>     the second dropdown for that type (the category name is 'Support' + the type's kName):
                            SupportFeedback  Information | Feature | Other
                            SupportIssue     High | Medium | Low   (the priority)
                          A new type needs only a SupportType row and a Support<Type> list.
        SupportStatus     Submitted | Open | InProgress | Closed. kName is what the code compares (Submitted, Open,
                          Closed); kDescription is what people see; kOrder is the order in the dropdown.
    Existing rows keep any label or order an administrator has changed (only new rows are added). Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = {[SchemaName]}.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @kw TABLE (Cat nvarchar(100), Name nvarchar(100), Descr nvarchar(100), Ord int, Field nvarchar(200));
INSERT @kw VALUES
    ('SupportType',     'Feedback',    'Feedback',    1, 'Support_Tickets.TypeID'),
    ('SupportType',     'Issue',       'Issue',       2, 'Support_Tickets.TypeID'),
    ('SupportFeedback', 'Information', 'Information', 1, 'Support_Tickets.CategoryID'),
    ('SupportFeedback', 'Feature',     'Feature',     2, 'Support_Tickets.CategoryID'),
    ('SupportFeedback', 'Other',       'Other',       3, 'Support_Tickets.CategoryID'),
    ('SupportIssue',    'High',        'High',        1, 'Support_Tickets.CategoryID'),
    ('SupportIssue',    'Medium',      'Medium',      2, 'Support_Tickets.CategoryID'),
    ('SupportIssue',    'Low',         'Low',         3, 'Support_Tickets.CategoryID'),
    ('SupportStatus',   'Submitted',   'Submitted',   1, 'Support_Tickets.TicketStatusID'),
    ('SupportStatus',   'Open',        'Open',        2, 'Support_Tickets.TicketStatusID'),
    ('SupportStatus',   'InProgress',  'In progress', 3, 'Support_Tickets.TicketStatusID'),
    ('SupportStatus',   'Closed',      'Closed',      4, 'Support_Tickets.TicketStatusID');
INSERT INTO {[SchemaName]}.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, w.Field, w.Cat, w.Name, w.Descr, w.Ord, GETDATE(), 'Setup'
FROM   @kw w
WHERE  NOT EXISTS (SELECT 1 FROM {[SchemaName]}.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = w.Cat AND x.kName = w.Name);
PRINT CONCAT('Support keywords added: ', @@ROWCOUNT);

-- who may run the support procedure from the portal (the procedure itself decides what each person may do)
DELETE {[SchemaName]}.Security_Permissions WHERE ProcName = 'Support_Manage';
INSERT INTO {[SchemaName]}.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('Support_Manage', '*',         'Any',         'Raise a ticket, reply, mark as read (own tickets; support staff: all)', GETDATE(), 'System'),
       ('Support_Manage', 'SETSTATUS', 'PortalAdmin', 'Change a ticket''s status (support staff)',                            GETDATE(), 'System');
