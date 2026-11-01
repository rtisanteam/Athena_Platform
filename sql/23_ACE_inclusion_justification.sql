/*  AthenaCE - justification for including each control (Statement of Applicability, ISO/IEC 27001:2022 6.1.3 d).

    Set once on the organisation's collection; every workbook's SoA picks it up.
    Schema (appended to base + Transactions_ tables in the same order):
      PlayBooks_Collection_Questions.pbqInclusionBasis          varchar(200)   comma list of InclusionBasis keywords
      PlayBooks_Collection_Questions.pbqInclusionJustification  varchar(1000)  why the control is needed
    Keywords (/System, category InclusionBasis):
      Risk treatment, Legal or regulatory, Contractual, Business requirement, Best practice

    ACE.Collection_Manage
      'SETJUSTIFICATION'    @inCollectionID, @inBasis, @inJustification [, @inSections] [, @inReferences]
      'CLEARJUSTIFICATION'  @inCollectionID [, @inSections] [, @inReferences]
        filters as elsewhere: comma lists, OR within a list, AND across lists, no filters = every question;
        @inBasis entries must be InclusionBasis keywords; NULL @inBasis / @inJustification keeps the current value.
      'LISTBASES'           the available bases

    Views (recreated):
      ACE.Workbooks_SoA_View          gains InclusionBasis, InclusionJustification (for applicable controls)
      ACE.Workbooks_SoA_Summary_View  gains ApplicableWithoutJustification
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @SysOrg, @Active, 'PlayBooks_Collection_Questions.pbqInclusionBasis', 'InclusionBasis', k.kName, k.kDescription, k.kOrder, GETDATE(), 'System'
FROM   (VALUES ('Risk treatment',        'Selected to treat an assessed risk',         1),
               ('Legal or regulatory',   'Required by law or regulation',              2),
               ('Contractual',           'Required by a contract or customer',         3),
               ('Business requirement',  'Required by the organisation''s own needs',  4),
               ('Best practice',         'Adopted as good practice',                   5)) k (kName, kDescription, kOrder)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'InclusionBasis' AND x.kName = k.kName);
GO

IF COL_LENGTH('ACE.PlayBooks_Collection_Questions', 'pbqInclusionBasis') IS NULL
    ALTER TABLE ACE.PlayBooks_Collection_Questions ADD pbqInclusionBasis varchar(200) NULL, pbqInclusionJustification varchar(1000) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Collection_Questions', 'pbqInclusionBasis') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Collection_Questions ADD pbqInclusionBasis varchar(200) NULL, pbqInclusionJustification varchar(1000) NULL;
GO

---------------------------------------------------------------------------------------------- procedure
CREATE OR ALTER PROCEDURE ACE.Collection_Manage (
        @inCmd              varchar(20),
        @inCollectionID     varchar(20)   = null,
        @inBasis            varchar(200)  = null,   -- comma list of InclusionBasis keywords
        @inJustification    varchar(1000) = null,
        @inSections         varchar(1000) = null,
        @inReferences       varchar(4000) = null,
        @inBy               varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Collection_Manage 'LISTBASES'
    exec ACE.Collection_Manage 'SETJUSTIFICATION', @inCollectionID = 'TZKAI332583877', @inReferences = 'A.5.34',
         @inBasis = 'Legal or regulatory', @inJustification = 'UK GDPR and Data Protection Act 2018'
    exec ACE.Collection_Manage 'SETJUSTIFICATION', @inCollectionID = 'TZKAI332583877', @inSections = 'A.7',
         @inBasis = 'Risk treatment, Best practice', @inJustification = 'Protects the office holding client records'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @Now        datetime    =   getdate(),
            @Unknown    varchar(4000),
            @Basis      varchar(200),
            @Rows       int

if @inCmd not in ('SETJUSTIFICATION', 'CLEARJUSTIFICATION', 'LISTBASES') BEGIN
    raiserror('Unknown command %s - use SETJUSTIFICATION, CLEARJUSTIFICATION or LISTBASES.', 16, 1, @inCmd); return 1;
END

if @inCmd = 'LISTBASES' BEGIN
    select  Basis = kName, Description = kDescription
    from    ACE.Keywords
    where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'InclusionBasis'
    order by kOrder
    return 0
END

if not exists (select 1 from ACE.Playbooks_Collection where Playbooks_CollectionID = @inCollectionID) BEGIN
    raiserror('Collection %s not found.', 16, 1, @inCollectionID); return 1;
END

---------------------------------------------------------------------------------------------- basis: validate and tidy
if @inCmd = 'SETJUSTIFICATION' BEGIN
    if @inBasis is null and @inJustification is null BEGIN
        raiserror('Give @inBasis and/or @inJustification.', 16, 1); return 1;
    END
    if @inBasis is not null BEGIN
        select  @Unknown = string_agg(trim(s.value), ', ')
        from    string_split(@inBasis, ',') s
        where   trim(s.value) <> ''
        and     not exists (select 1 from ACE.Keywords k
                            where k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'InclusionBasis'
                            and k.kName = trim(s.value))
        if @Unknown is not null BEGIN
            raiserror('Unknown inclusion basis: %s. Use LISTBASES to see the options.', 16, 1, @Unknown); return 1;
        END
        -- keyword spelling and order
        select  @Basis = string_agg(k.kName, ', ') within group (order by k.kOrder)
        from    ACE.Keywords k
        where   k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'InclusionBasis'
        and     exists (select 1 from string_split(@inBasis, ',') s where trim(s.value) = k.kName)
    END
END

---------------------------------------------------------------------------------------------- which questions
declare @Q      table ( QuestionID nvarchar(20) primary key, Section varchar(60), SectionCode varchar(60), Reference varchar(10) )
declare @Wanted table ( Kind char(1), Token varchar(200), Ord int, primary key (Kind, Token) )
declare @Hit    table ( QuestionID nvarchar(20) primary key )

insert into @Q
select  PlayBooks_Collection_QuestionsID, pbqSection, left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQNumber
from    ACE.PlayBooks_Collection_Questions
where   Playbooks_CollectionID = @inCollectionID

insert into @Wanted
select  'S', trim(value), min(ordinal) from string_split(@inSections,   ',', 1) where trim(value) <> '' group by trim(value)
union all
select  'R', trim(value), min(ordinal) from string_split(@inReferences, ',', 1) where trim(value) <> '' group by trim(value)

select  @Unknown    =   string_agg( case w.Kind when 'S' then 'section ' else 'reference ' end + w.Token, ', ')
                        within group (order by w.Kind desc, w.Ord)
from    @Wanted w
where   ( w.Kind = 'S' and not exists (select 1 from @Q q where w.Token in (q.Section, q.SectionCode)) )
or      ( w.Kind = 'R' and not exists (select 1 from @Q q where q.Reference = w.Token) )
if @Unknown is not null BEGIN raiserror('Not found in collection %s: %s.', 16, 1, @inCollectionID, @Unknown); return 1; END

insert into @Hit
select  q.QuestionID
from    @Q q
where   ( not exists (select 1 from @Wanted where Kind = 'S')
          or exists  (select 1 from @Wanted w where w.Kind = 'S' and w.Token in (q.Section, q.SectionCode)) )
and     ( not exists (select 1 from @Wanted where Kind = 'R')
          or exists  (select 1 from @Wanted w where w.Kind = 'R' and w.Token = q.Reference) )

if not exists (select 1 from @Hit) BEGIN raiserror('No questions match all of the filters supplied.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- update
if @inCmd = 'SETJUSTIFICATION'
    update  q
    set     pbqInclusionBasis           =   coalesce(@Basis, q.pbqInclusionBasis),
            pbqInclusionJustification   =   coalesce(nullif(trim(@inJustification), ''), q.pbqInclusionJustification),
            Modified = @Now, ModifiedBy = @inBy
    from    ACE.PlayBooks_Collection_Questions q join @Hit h on h.QuestionID = q.PlayBooks_Collection_QuestionsID
else
    update  q
    set     pbqInclusionBasis = null, pbqInclusionJustification = null, Modified = @Now, ModifiedBy = @inBy
    from    ACE.PlayBooks_Collection_Questions q join @Hit h on h.QuestionID = q.PlayBooks_Collection_QuestionsID
select @Rows = @@rowcount

select  Updated = @Rows, Basis = @Basis, Justification = nullif(trim(@inJustification), ''),
        Refs = ( select string_agg(q.Reference, ', ') within group (order by q.Reference) from @Q q join @Hit h on h.QuestionID = q.QuestionID )
return 0
GO

---------------------------------------------------------------------------------------------- views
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
            InclusionBasis          =   case when r.pbqrResponse = 'Not applicable' then null else q.pbqInclusionBasis end,
            InclusionJustification  =   case when r.pbqrResponse = 'Not applicable' then null else q.pbqInclusionJustification end,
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
                                             / nullif(sum(case when s.Score is not null then 1 else 0 end), 0) as decimal(5,1)),
            ApplicableWithoutJustification
                                    =   sum(case when s.Applicable = 'Yes' and isnull(s.InclusionBasis, '') = ''
                                                 and isnull(s.InclusionJustification, '') = '' then 1 else 0 end)
from        ACE.Workbooks_SoA_View s
group by    s.WorkbooksID, s.WorkBookName, s.Organisation, s.CollectionTitle
GO
