/*  AthenaCE - Statement of Applicability (SoA) reporting.

    ACE.Workbooks_SoA_View - one row per Annex A control for each workbook, built from the workbook's collection
    so every control appears (ISO/IEC 27001:2022 clause 6.1.3 d):
      ControlRef, Control, Theme             reference, title and theme (Organizational / People / Physical / Technological)
      Applicable                              Yes / No (No = answered Not applicable) / Not in this workbook
      ExclusionJustification                  the reason recorded with Not applicable
      ImplementationStatus                    Implemented / Partially implemented / Not implemented / Not yet assessed /
                                              Not applicable / Not in this workbook
      ImplementationNotes, Evidence           the answer comment and evidence for applicable controls
      Score                                   100 / 50 / 0 (NULL for Not applicable or unanswered)
      OwnerGroup, Responsible, Accountable    the group the control is assigned to and its R and A members
      AnsweredBy, AnsweredDate
    Annex A controls are the collection questions whose section starts with 'A.'.

    ACE.Workbooks_SoA_Summary_View - one row per workbook:
      Controls, Applicable, NotApplicable, NotInWorkbook, Implemented, PartiallyImplemented, NotImplemented,
      NotYetAssessed, ImplementedPct (fully implemented / applicable), ScorePct (average score of assessed applicable controls)

    Example:
      SELECT * FROM ACE.Workbooks_SoA_View WHERE WorkBookName = 'ISO 27001 Assessment 2027 Q1' ORDER BY ControlOrder;
    Safe to re-run.
*/
SET NOCOUNT ON;
GO

CREATE OR ALTER VIEW ACE.Workbooks_SoA_View
as
select      w.WorkbooksID,
            w.WorkBookName,
            Organisation            =   o.oName,
            CollectionTitle         =   c.pbTitle,
            WorkbookStart           =   w.AssignedDate,
            WorkbookDue             =   w.DueDate,
            ControlOrder            =   q.pbqQOrder,
            ControlRef              =   q.pbqQNumber,
            Control                 =   q.pbqSubSection,
            Theme                   =   cat.pbqcCategoryName,
            Applicable              =   case when a.Workbooks_AssignmentsID is null       then 'Not in this workbook'
                                             when r.pbqrResponse = 'Not applicable'        then 'No'
                                             else 'Yes' end,
            ExclusionJustification  =   case when r.pbqrResponse = 'Not applicable' then a.AnswerComment end,
            ImplementationStatus    =   case when a.Workbooks_AssignmentsID is null                       then 'Not in this workbook'
                                             when a.PlayBooks_Collection_Questions_ResponsesID is null     then 'Not yet assessed'
                                             when r.pbqrResponse = 'Fully implemented'                     then 'Implemented'
                                             else r.pbqrResponse end,
            ImplementationNotes     =   case when r.pbqrResponse <> 'Not applicable' then a.AnswerComment end,
            Evidence                =   a.Fileupload,
            Score                   =   r.pbqrScore,
            OwnerGroup              =   g.gName,
            Responsible             =   ( select string_agg(m.MemberName, ', ') within group (order by m.MemberName)
                                          from ACE.Groups_Members_View m where m.GroupsID = g.GroupsID and m.RACI = 'R' ),
            Accountable             =   ( select top 1 m.MemberName
                                          from ACE.Groups_Members_View m where m.GroupsID = g.GroupsID and m.RACI = 'A' ),
            a.AnsweredBy,
            a.AnsweredDate,
            QuestionPlain           =   q.pbqQuestionPlain,
            a.Workbooks_AssignmentsID
from        ACE.Workbooks                                   w
join        ACE.Organisations                               o   on  o.OrganisationsID = w.OrganisationsID
join        ACE.Playbooks_Collection                        c   on  c.Playbooks_CollectionID = w.PlayBooks_CollectionID
join        ACE.PlayBooks_Collection_Questions              q   on  q.Playbooks_CollectionID = w.PlayBooks_CollectionID
                                                                and q.pbqSection like 'A.%'
left join   ACE.Workbooks_Assignments                       a   on  a.WorkbooksID = w.WorkbooksID
                                                                and a.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
left join   ACE.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
left join   ACE.PlayBooks_Collection_Questions_Categories   cat on  cat.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
left join   ACE.Groups                                      g   on  g.GroupsID = coalesce(a.GroupsID, q.GroupsID)
GO

CREATE OR ALTER VIEW ACE.Workbooks_SoA_Summary_View
as
select      s.WorkbooksID,
            s.WorkBookName,
            s.Organisation,
            s.CollectionTitle,
            WorkbookStart           =   min(s.WorkbookStart),
            WorkbookDue             =   min(s.WorkbookDue),
            Controls                =   count(*),
            Applicable              =   sum(case when s.Applicable = 'Yes' then 1 else 0 end),
            NotApplicable           =   sum(case when s.Applicable = 'No'  then 1 else 0 end),
            NotInWorkbook           =   sum(case when s.Applicable = 'Not in this workbook' then 1 else 0 end),
            Implemented             =   sum(case when s.ImplementationStatus = 'Implemented'           then 1 else 0 end),
            PartiallyImplemented    =   sum(case when s.ImplementationStatus = 'Partially implemented' then 1 else 0 end),
            NotImplemented          =   sum(case when s.ImplementationStatus = 'Not implemented'       then 1 else 0 end),
            NotYetAssessed          =   sum(case when s.ImplementationStatus = 'Not yet assessed'      then 1 else 0 end),
            ImplementedPct          =   cast(100.0 * sum(case when s.ImplementationStatus = 'Implemented' then 1 else 0 end)
                                             / nullif(sum(case when s.Applicable = 'Yes' then 1 else 0 end), 0) as decimal(5,1)),
            ScorePct                =   cast(sum(isnull(s.Score, 0))
                                             / nullif(sum(case when s.Score is not null then 1 else 0 end), 0) as decimal(5,1))
from        ACE.Workbooks_SoA_View s
group by    s.WorkbooksID, s.WorkBookName, s.Organisation, s.CollectionTitle
GO
