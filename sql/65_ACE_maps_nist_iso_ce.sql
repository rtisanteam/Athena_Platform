/*  65_ACE_maps_nist_iso_ce.sql  (Athena-CE, 1 Dec 2026)

    The Store-level mappings between standards (Rab, 1 Dec 2026: "if someone is ISO 27001 aligned we can then create a
    NIST workbook answering the questions that ISO already answers"; mappings kept at Store level). Each row says that a
    requirement of one standard covers one of another, by their question keys (the same in every copy of the playbooks):
        Full     the same requirement: a confirmed answer can be proposed as it is
        Partial  it covers part of it: at most the half-way answer is proposed (e.g. Partly met), to be confirmed
    Workbook_Prefill reads them in both directions, and through links (CMMC's requirements are copied from NIST SP 800-171,
    so these mappings serve CMMC too). Portal_Playbook_Content shows them on each question ("Also covers").
        ISO/IEC 27001:2022 (clauses and Annex A)  <->  NIST SP 800-171 Rev 2
        Cyber Essentials                          <->  NIST SP 800-171 Rev 2
    Our own judgement, conservative (Full only where the requirements clearly match); to be reviewed by a specialist and
    extended over time. Replaces the rows it owns each time it runs. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active'),
        @ISO nvarchar(80) = N'ISO/IEC 27001:2022 Information Security', @CE nvarchar(80) = N'Cyber Essentials', @NIST nvarchar(80) = N'NIST SP 800-171';
DECLARE @M TABLE (FromStd char(3), FromKey varchar(40), ToNum varchar(20), Strength varchar(10));
INSERT @M VALUES
-- ISO 27001:2022 -> NIST SP 800-171 (AC)
('ISO','A.5.15','3.1.1','Partial'),('ISO','A.5.16','3.1.1','Partial'),('ISO','A.5.15','3.1.2','Partial'),('ISO','A.8.3','3.1.2','Partial'),
('ISO','A.5.14','3.1.3','Partial'),('ISO','A.5.3','3.1.4','Full'),('ISO','A.8.2','3.1.5','Partial'),('ISO','A.8.2','3.1.6','Partial'),
('ISO','A.8.2','3.1.7','Partial'),('ISO','A.8.5','3.1.8','Partial'),('ISO','A.8.1','3.1.10','Partial'),('ISO','A.7.7','3.1.10','Partial'),
('ISO','A.8.5','3.1.11','Partial'),('ISO','A.6.7','3.1.12','Partial'),('ISO','A.8.24','3.1.13','Partial'),('ISO','A.8.20','3.1.14','Partial'),
('ISO','A.8.2','3.1.15','Partial'),('ISO','A.8.20','3.1.16','Partial'),('ISO','A.8.20','3.1.17','Partial'),('ISO','A.8.1','3.1.18','Partial'),
('ISO','A.8.1','3.1.19','Partial'),('ISO','A.5.14','3.1.20','Partial'),('ISO','A.7.10','3.1.21','Partial'),('ISO','A.5.14','3.1.22','Partial'),
-- AT
('ISO','A.6.3','3.2.1','Full'),('ISO','A.6.3','3.2.2','Partial'),('ISO','A.6.3','3.2.3','Partial'),
-- AU
('ISO','A.8.15','3.3.1','Full'),('ISO','A.8.15','3.3.2','Partial'),('ISO','A.8.15','3.3.3','Partial'),('ISO','A.8.15','3.3.4','Partial'),
('ISO','A.8.16','3.3.5','Partial'),('ISO','A.8.15','3.3.6','Partial'),('ISO','A.8.17','3.3.7','Full'),('ISO','A.8.15','3.3.8','Partial'),
('ISO','A.8.15','3.3.9','Partial'),
-- CM
('ISO','A.5.9','3.4.1','Partial'),('ISO','A.8.9','3.4.1','Partial'),('ISO','A.8.9','3.4.2','Full'),('ISO','A.8.32','3.4.3','Full'),
('ISO','A.8.32','3.4.4','Partial'),('ISO','A.8.32','3.4.5','Partial'),('ISO','A.8.9','3.4.6','Partial'),('ISO','A.8.9','3.4.7','Partial'),
('ISO','A.8.19','3.4.8','Partial'),('ISO','A.8.19','3.4.9','Full'),
-- IA
('ISO','A.5.16','3.5.1','Full'),('ISO','A.8.5','3.5.2','Partial'),('ISO','A.5.17','3.5.2','Partial'),('ISO','A.8.5','3.5.3','Partial'),
('ISO','A.8.5','3.5.4','Partial'),('ISO','A.5.16','3.5.5','Partial'),('ISO','A.5.18','3.5.6','Partial'),('ISO','A.5.17','3.5.7','Partial'),
('ISO','A.5.17','3.5.8','Partial'),('ISO','A.5.17','3.5.9','Partial'),('ISO','A.5.17','3.5.10','Partial'),('ISO','A.8.5','3.5.11','Partial'),
-- IR
('ISO','A.5.24','3.6.1','Partial'),('ISO','A.5.26','3.6.1','Partial'),('ISO','A.6.8','3.6.2','Partial'),('ISO','A.5.26','3.6.2','Partial'),
('ISO','A.5.24','3.6.3','Partial'),
-- MA
('ISO','A.7.13','3.7.1','Full'),('ISO','A.7.13','3.7.2','Partial'),('ISO','A.7.14','3.7.3','Partial'),('ISO','A.8.7','3.7.4','Partial'),
('ISO','A.7.13','3.7.5','Partial'),('ISO','A.7.13','3.7.6','Partial'),
-- MP
('ISO','A.7.10','3.8.1','Partial'),('ISO','A.7.10','3.8.2','Partial'),('ISO','A.7.14','3.8.3','Full'),('ISO','A.5.13','3.8.4','Full'),
('ISO','A.7.10','3.8.5','Partial'),('ISO','A.8.24','3.8.6','Partial'),('ISO','A.7.10','3.8.7','Partial'),('ISO','A.7.10','3.8.8','Partial'),
('ISO','A.8.13','3.8.9','Partial'),
-- PS
('ISO','A.6.1','3.9.1','Full'),('ISO','A.6.5','3.9.2','Partial'),('ISO','A.5.18','3.9.2','Partial'),
-- PE
('ISO','A.7.1','3.10.1','Partial'),('ISO','A.7.2','3.10.1','Partial'),('ISO','A.7.4','3.10.2','Partial'),('ISO','A.7.11','3.10.2','Partial'),
('ISO','A.7.2','3.10.3','Partial'),('ISO','A.7.2','3.10.4','Partial'),('ISO','A.7.2','3.10.5','Partial'),('ISO','A.6.7','3.10.6','Partial'),
('ISO','A.7.9','3.10.6','Partial'),
-- RA
('ISO','6.1.2','3.11.1','Partial'),('ISO','A.8.8','3.11.2','Partial'),('ISO','A.8.8','3.11.3','Partial'),
-- CA
('ISO','9.2','3.12.1','Partial'),('ISO','A.5.35','3.12.1','Partial'),('ISO','10.2','3.12.2','Partial'),('ISO','9.1','3.12.3','Partial'),
('ISO','A.5.37','3.12.4','Partial'),
-- SC
('ISO','A.8.20','3.13.1','Partial'),('ISO','A.8.27','3.13.2','Partial'),('ISO','A.8.22','3.13.3','Partial'),('ISO','A.8.22','3.13.5','Partial'),
('ISO','A.8.20','3.13.6','Partial'),('ISO','A.6.7','3.13.7','Partial'),('ISO','A.8.24','3.13.8','Partial'),('ISO','A.5.14','3.13.8','Partial'),
('ISO','A.8.20','3.13.9','Partial'),('ISO','A.8.24','3.13.10','Partial'),('ISO','A.8.24','3.13.11','Partial'),('ISO','A.8.21','3.13.15','Partial'),
('ISO','A.8.24','3.13.16','Partial'),
-- SI
('ISO','A.8.8','3.14.1','Partial'),('ISO','A.8.7','3.14.2','Full'),('ISO','A.5.7','3.14.3','Partial'),('ISO','A.8.7','3.14.4','Partial'),
('ISO','A.8.7','3.14.5','Partial'),('ISO','A.8.16','3.14.6','Partial'),('ISO','A.8.16','3.14.7','Partial'),
-- Cyber Essentials -> NIST SP 800-171
('CEF','E1','3.1.1','Partial'),('CEF','E2','3.1.1','Partial'),('CEF','E3','3.1.5','Partial'),('CEF','E4','3.1.6','Partial'),
('CEF','C7','3.1.8','Partial'),('CEF','C6','3.1.10','Partial'),('CEF','A4','3.4.1','Partial'),('CEF','C1','3.4.2','Partial'),
('CEF','C3','3.4.6','Partial'),('CEF','C3','3.4.7','Partial'),('CEF','C4','3.4.7','Partial'),('CEF','F4','3.4.8','Partial'),
('CEF','F4','3.4.9','Partial'),('CEF','E2','3.5.1','Partial'),('CEF','C5','3.5.2','Partial'),('CEF','E8','3.5.3','Partial'),
('CEF','E5','3.5.6','Partial'),('CEF','E6','3.5.7','Partial'),('CEF','E5','3.9.2','Partial'),('CEF','B1','3.13.1','Partial'),
('CEF','B5','3.13.6','Partial'),('CEF','D3','3.14.1','Partial'),('CEF','D1','3.14.1','Partial'),('CEF','F1','3.14.2','Partial'),
('CEF','F2','3.14.4','Partial'),('CEF','F2','3.14.5','Partial'),('CEF','F3','3.14.6','Partial');

BEGIN TRAN;
DELETE ACE.Playbooks_Maps WHERE ToStandard = @NIST AND FromStandard IN (@ISO, @CE);
INSERT INTO ACE.Playbooks_Maps (OrganisationsID, StatusID, FromStandard, FromKey, ToStandard, ToKey, Strength, Created, CreatedBy)
SELECT DISTINCT @Sys, @Active, CASE m.FromStd WHEN 'ISO' THEN @ISO ELSE @CE END,
       CONCAT(CASE m.FromStd WHEN 'ISO' THEN 'ISO27001:' ELSE 'CEF:' END, m.FromKey), @NIST, CONCAT('NIST171:', m.ToNum), m.Strength, GETDATE(), 'Setup'
FROM   @M m;
COMMIT;
-- every key must be a question of the published Store playbooks
SELECT Rows = COUNT(*), FullMatches = SUM(CASE WHEN x.Strength = 'Full' THEN 1 ELSE 0 END), NistCovered = COUNT(DISTINCT x.ToKey),
       UnknownFrom = SUM(x.UnknownFrom), UnknownTo = SUM(x.UnknownTo)
FROM  (SELECT m.Strength, m.ToKey,
              UnknownFrom = CASE WHEN f.QuestionKey IS NULL THEN 1 ELSE 0 END, UnknownTo = CASE WHEN t.QuestionKey IS NULL THEN 1 ELSE 0 END
       FROM   ACE.Playbooks_Maps m
       OUTER APPLY (SELECT TOP 1 q.QuestionKey FROM ACE.Playbooks_Questions q JOIN ACE.Playbooks p ON p.PlaybooksID = q.PlaybooksID
                    WHERE p.ShortName = m.FromStandard AND ACE.KWName(p.LevelID) = 'Store' AND q.QuestionKey = m.FromKey) f
       OUTER APPLY (SELECT TOP 1 q.QuestionKey FROM ACE.Playbooks_Questions q JOIN ACE.Playbooks p ON p.PlaybooksID = q.PlaybooksID
                    WHERE p.ShortName = m.ToStandard AND ACE.KWName(p.LevelID) = 'Store' AND q.QuestionKey = m.ToKey) t
       WHERE  m.ToStandard = @NIST) x;
SELECT Unknown = m.FromKey FROM ACE.Playbooks_Maps m WHERE m.ToStandard = @NIST
AND NOT EXISTS (SELECT 1 FROM ACE.Playbooks_Questions q JOIN ACE.Playbooks p ON p.PlaybooksID = q.PlaybooksID
                WHERE p.ShortName = m.FromStandard AND ACE.KWName(p.LevelID) = 'Store' AND q.QuestionKey = m.FromKey);
