/*  30_CFG_file_kinds.sql  (CFGC 6.11.13.025 - two kinds of client file, answering workbooks on the restructured engine)
    A client sends more than one kind of file; each is imported into its own Data Harvester data set (its own raw and store
    tables, column map and checks), named after the organisation and the kind:
        Transactions    customer invoices and payments (accounts receivable)   <Org>_AR        (the data sets there are today)
        Supplier        supplier invoices and payments                          <Org>_Supplier
    The kinds are keywords (DataFileKind), so more can be added. Both start with the same checks: the general rules in
    CFG.DHS_ConfigValidationRules apply to every data set, and a rule for one ReportType overrides the general one, so a
    kind's checks can be changed later without touching the other.
    This script (after 28, which adds the columns, and the engine code):
        1. the keywords DataFileKind
        2. existing uploads are Transactions
        3. permissions: Workbook_Respond (answering a workbook)
        4. the AR model: its upload item is the Transactions file; a second question asks for the Supplier file (the same
           date, upload, comment and template link), in every copy of the playbook (Store, Libraries, workbooks)
        5. the workbook page's instructions say how to answer and upload (unless someone has changed them)
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
---------------------------------------------------------------------------------------------- 1. keywords
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, 'Playbooks_AnswerData.DataSetKind', 'DataFileKind', k.Name, k.Descr, k.Ord, GETDATE(), 'Setup'
FROM   (VALUES ('Transactions', 'Customer transactions (invoices and payments)', 1),
               ('Supplier',     'Supplier transactions (invoices and payments)', 2)) k (Name, Descr, Ord)
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = 'DataFileKind' AND x.kName = k.Name);
PRINT CONCAT('DataFileKind keywords added: ', @@ROWCOUNT);
GO
---------------------------------------------------------------------------------------------- 2. existing uploads
UPDATE u SET FileKind = s.FileKind
FROM   CFG.Data_Uploads u JOIN CFG.Data_Sets s ON s.ReportOwner = u.ReportOwner AND s.ReportType = u.ReportType
WHERE  u.FileKind IS NULL;
GO
---------------------------------------------------------------------------------------------- 3. permissions
MERGE CFG.Security_Permissions AS t
USING (VALUES ('Workbook_Respond', 'ANSWER', 'Write', 'Answer a workbook question'),
              ('Workbook_Respond', 'VALUE',  'Write', 'Give what an answer asks for (a date, a comment ...)')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
GO
---------------------------------------------------------------------------------------------- 4. the AR model
UPDATE CFG.Playbooks_AnswerData SET DataSetKind = 'Transactions' WHERE DataKey = 'TRANSFILE' AND DataSetKind IS NULL;

DECLARE @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Now datetime = GETDATE();
DECLARE @PB TABLE (PlaybooksID nvarchar(20) PRIMARY KEY, OrganisationsID nvarchar(20));
INSERT @PB
SELECT q.PlaybooksID, q.OrganisationsID FROM CFG.Playbooks_Questions q
WHERE  q.QuestionKey = 'TRANSACTIONS'
AND    NOT EXISTS (SELECT 1 FROM CFG.Playbooks_Questions s WHERE s.PlaybooksID = q.PlaybooksID AND s.QuestionKey = 'SUPPLIERS');

BEGIN TRAN;
-- the question: a copy of the transactions question, about the supplier file
INSERT INTO CFG.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title,
       QuestionFormal, Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID, RiskStatement, CommentRequired,
       ResponsibleGroup, AccountableGroup, ConsultedGroup, InformedGroup, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, q.OrganisationsID, q.PlaybooksID, 'SUPPLIERS', N'Supplier data', q.DisplayOrder + 10, '2', NULL,
       N'You will need extracts of your supplier invoices and payments from your financial system, so the payments you make can be analysed alongside the cash you collect.',
       N'Do you have supplier transactions data for your business?',
       N'At least 12 months of invoices from your suppliers, with their due and payment dates. Use the template if you are not sure what to include.',
       q.RequirementBasisID, q.RequirementText, q.WhyItMatters, q.Weighting, q.ImpactID, q.RiskStatement, q.CommentRequired,
       q.ResponsibleGroup, q.AccountableGroup, q.ConsultedGroup, q.InformedGroup, 1, '1.0', @Now, 'Setup'
FROM   CFG.Playbooks_Questions q JOIN @PB p ON p.PlaybooksID = q.PlaybooksID
WHERE  q.QuestionKey = 'TRANSACTIONS';

-- its answers: the same as the transactions question's
INSERT INTO CFG.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal,
       Answer, Description, Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, a.OrganisationsID, a.PlaybooksID, nq.Playbooks_QuestionsID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal,
       REPLACE(a.Answer, N'the data', N'the supplier data'), a.Description, a.Score, a.RiskLevelID, a.RequiresComment, a.IsIncluded, '1.0', @Now, 'Setup'
FROM   CFG.Playbooks_Answers a
JOIN   CFG.Playbooks_Questions oq ON oq.Playbooks_QuestionsID = a.Playbooks_QuestionsID AND oq.QuestionKey = 'TRANSACTIONS'
JOIN   CFG.Playbooks_Questions nq ON nq.PlaybooksID = a.PlaybooksID AND nq.QuestionKey = 'SUPPLIERS'
JOIN   @PB p ON p.PlaybooksID = a.PlaybooksID;

-- what each answer asks for: the same items, keyed SUPP..., the upload being the Supplier file
INSERT INTO CFG.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID,
       IsRequired, HelpText, LinkUrl, Options, DataSetKind, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, d.OrganisationsID, d.PlaybooksID, na.Playbooks_AnswersID,
       CASE d.DataKey WHEN 'TRANSFILE' THEN 'SUPPFILE' ELSE CONCAT('SUPP', d.DataKey) END, d.DataOrder,
       CASE d.DataKey WHEN 'TRANSFILE' THEN N'Upload the supplier file' ELSE d.Prompt END,
       CASE d.DataKey WHEN 'TRANSFILE' THEN N'Supplier file' ELSE CONCAT(N'Supplier ', LOWER(LEFT(d.Name, 1)), SUBSTRING(d.Name, 2, 100)) END,
       d.ResponseTypeID, d.IsRequired, d.HelpText, d.LinkUrl, d.Options,
       CASE WHEN d.DataKey = 'TRANSFILE' THEN 'Supplier' END, d.IsIncluded, '1.0', @Now, 'Setup'
FROM   CFG.Playbooks_AnswerData d
JOIN   CFG.Playbooks_Answers oa ON oa.Playbooks_AnswersID = d.Playbooks_AnswersID
JOIN   CFG.Playbooks_Questions oq ON oq.Playbooks_QuestionsID = oa.Playbooks_QuestionsID AND oq.QuestionKey = 'TRANSACTIONS'
JOIN   CFG.Playbooks_Questions nq ON nq.PlaybooksID = d.PlaybooksID AND nq.QuestionKey = 'SUPPLIERS'
JOIN   CFG.Playbooks_Answers na ON na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID AND na.AnswerKey = oa.AnswerKey
JOIN   @PB p ON p.PlaybooksID = d.PlaybooksID;

-- each playbook's notes history says what changed
DECLARE @id nvarchar(20);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT PlaybooksID FROM @PB;
OPEN c; FETCH NEXT FROM c INTO @id;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC CFG.Notes_Log @inTable = 'Playbooks', @inID = @id, @inBy = 'Setup',
         @inText = N'Question 2 added: the supplier transactions file (its own data set, checked by the same rules as the transaction file for now).';
    FETCH NEXT FROM c INTO @id;
END
CLOSE c; DEALLOCATE c;
COMMIT;
DECLARE @Added int = (SELECT COUNT(*) FROM @PB);
PRINT CONCAT('Supplier question added to ', @Added, ' playbook(s).');
GO
SELECT p.PlaybooksID, Level = CFG.KWName(p.LevelID), q.QuestionNumber, q.QuestionKey, d.DataKey, Type = CFG.KWName(d.ResponseTypeID), d.DataSetKind
FROM   CFG.Playbooks p
JOIN   CFG.Playbooks_Questions q ON q.PlaybooksID = p.PlaybooksID
JOIN   CFG.Playbooks_Answers a ON a.Playbooks_QuestionsID = q.Playbooks_QuestionsID
JOIN   CFG.Playbooks_AnswerData d ON d.Playbooks_AnswersID = a.Playbooks_AnswersID
WHERE  CFG.KWName(d.ResponseTypeID) = 'Upload'
ORDER  BY p.PlaybooksID, q.DisplayOrder;
GO
---------------------------------------------------------------------------------------------- 5. the workbook page's instructions (only if nobody has changed them)
UPDATE CFG.Screen_Instructions
SET    LookingAt = N'A workbook: the playbook as it was when the workbook was created, with the rules it uses. Each question shows the answers you can give and, under Your answer, what you have given.',
       WhatYouCanDo = N'Choose an answer for each question, then give what it asks for: the data date first, then upload the file. Transaction and supplier files each go into their own data set. After an upload: map its columns if asked, run the checks, decide on any flagged rows, then load. Your first answer starts the workbook; until then you can still include or exclude rules, or move it to a newer version (Actions). Every change is kept on the Notes tab.',
       Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  ScreenKey = 'Playbook.Workbook' AND (ModifiedBy IS NULL OR ModifiedBy = 'Setup');
GO
