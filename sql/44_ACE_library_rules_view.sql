/*  44_ACE_library_rules_view.sql  (release 6.11.11.001 - the grid view of a library playbook)

    Each library question with its rule: the kind of answer, unit, direction, pass/warn/min/max values, evidence, impact
    and risk. Read by the portal's Grid view of a playbook (Store -> playbook -> Questions -> Grid), through
    Portal_Library_Rules, which shows only playbooks whose content the session's organisation may see. Safe to run again.
*/
SET NOCOUNT ON;
GO

CREATE OR ALTER VIEW ACE.Library_Rules_View AS
--[1.0  11/11/26  Rab / Claude  questions without a rule are Choice, Medium impact]
SELECT q.Playbooks_LibraryID, q.PlayBooks_Library_QuestionsID, QuestionOrder = q.pbqQOrder,
       Section = q.pbqSection, SubSection = q.pbqSubSection, Reference = q.pbqQNumber,
       AnswerType = ISNULL(r.AnswerType, 'Choice'), r.ParentReference, r.Unit, r.Direction, r.PassValue, r.WarnValue, r.MinValue, r.MaxValue,
       r.EvidenceType, Impact = ISNULL(r.Impact, 'Medium'), r.RiskStatement
FROM   ACE.PlayBooks_Library_Questions q
LEFT JOIN ACE.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = q.Playbooks_LibraryID AND r.Reference = q.pbqQNumber;
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Rules AS
SELECT * FROM ACE.Library_Rules_View WHERE ACE.Library_CanSeeContent(Playbooks_LibraryID) = 1;
GO

SELECT l.pbName, r.AnswerType, Questions = COUNT(*)
FROM   ACE.Library_Rules_View r JOIN ACE.Playbooks_Library l ON l.Playbooks_LibraryID = r.Playbooks_LibraryID
GROUP  BY l.pbName, r.AnswerType ORDER BY l.pbName, r.AnswerType;
GO
