/*  35_ACE_workbook_playbook_name.sql  (portal release 6.11.1.002)

    A collection's title is now the organisation's own description of it (e.g. "charity therapy services"); the portal
    shows "<organisation> (<title>)" with the standard underneath. Workbooks_View therefore also gives the playbook
    (standard) name and version, so a workbook can show both.
    Safe to run again.
*/
SET NOCOUNT ON;
GO

CREATE OR ALTER VIEW ACE.Workbooks_View
as
select      w.OrganisationsID,
            Organisation        =   o.oName,
            w.WorkbooksID,
            w.WorkBookName,
            w.PlayBooks_CollectionID,
            CollectionTitle     =   c.pbTitle,
            w.Playbooks_LibraryID,
            StartDate           =   w.AssignedDate,
            w.DueDate,
            w.CompletionDate,
            w.TotalQuestions,
            w.CompletedQuestions,
            ProgressPct         =   cast(100.0 * isnull(w.CompletedQuestions, 0) / nullif(w.TotalQuestions, 0) as decimal(5,1)),
            WorkbookState       =   case when w.CompletionDate is not null then 'Complete'
                                         when w.AssignedDate > getdate() then 'Scheduled'
                                         when w.DueDate < getdate() then 'Overdue'
                                         else 'In progress' end,
            w.SectionFilter,
            w.CategoryFilter,
            w.ReferenceFilter,
            w.ExcludeFilter,
            w.ExclusionReason,
            PlaybookName        =   c.pbName,
            PlaybookVersion     =   c.pbVersion
from        ACE.Workbooks               w
join        ACE.Organisations           o   on  o.OrganisationsID = w.OrganisationsID
left join   ACE.Playbooks_Collection    c   on  c.Playbooks_CollectionID = w.PlayBooks_CollectionID
GO
EXEC sp_refreshview 'ACE.Portal_Workbooks';
GO
