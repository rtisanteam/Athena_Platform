-- Code: View  Playbooks_Submissions  v1.0  Every submission to the Store: when, by whom, the decision and its reason
CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_Submissions AS
-- each submission is its own Store row (kept, even when rejected), so the count of submissions, rejections and
-- resubmissions for a Library playbook is a count of these rows
SELECT s.PlaybooksID AS StorePlaybooksID, s.SourcePlaybooksID AS LibraryPlaybooksID, s.ShortName,
       Version = CONCAT(s.VersionMajor, '.', s.VersionMinor), s.PublisherOrganisationsID, Publisher = po.oName,
       PlaybookType = {[SchemaName]}.KWName(s.PlaybookTypeID), Decision = {[SchemaName]}.KWName(s.PublishStatusID),
       s.SubmittedDate, s.SubmittedBy, s.ReviewedDate, s.ReviewedBy, s.ReviewReason, s.PublishedDate,
       SubmissionNo = ROW_NUMBER() OVER (PARTITION BY s.SourcePlaybooksID ORDER BY s.SubmittedDate, s.ID)
FROM   {[SchemaName]}.Playbooks s
LEFT JOIN {[SchemaName]}.Organisations po ON po.OrganisationsID = s.PublisherOrganisationsID
WHERE  s.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Store');
