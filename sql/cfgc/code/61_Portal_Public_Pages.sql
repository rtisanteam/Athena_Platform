-- Code: View  Portal_Public_Pages  v1.1  The public pages of the signed-in organisation and those below it, for their administrators
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Public_Pages AS
-- Rab, 5 Dec 2026 (docs/public-offer-design.md): an organisation's public page settings (Public_Manage PAGESAVE). One row
-- per organisation the session can see, with or without a page yet (HasPage), so the Organisation record can offer one.
SELECT o.OrganisationsID, Organisation = o.oName, CompanyCode = o.oLoginCode, LogoPath = o.oLogoPath,
       HasPage = CAST(CASE WHEN p.Public_PagesID IS NULL THEN 0 ELSE 1 END AS bit),
       p.PublicCode, IsOn = ISNULL(p.IsOn, 0), p.Title, p.Welcome, p.ContactName, p.ContactEmail, p.ContactPhone, p.Website,
       FeedbackOn = ISNULL(p.FeedbackOn, 1), RegisterOn = ISNULL(p.RegisterOn, 1), p.JoinOrganisationsID,
       JoinOrganisation = j.oName, JoinCompanyCode = j.oLoginCode,
       p.Quote, p.QuoteBy,   -- 1.1
       Unread = (SELECT COUNT(*) FROM {[SchemaName]}.Public_Feedback f WHERE f.OrganisationsID = o.OrganisationsID AND f.ReadDate IS NULL),
       Members = (SELECT COUNT(*) FROM {[SchemaName]}.Users u WHERE u.OrganisationsID = ISNULL(p.JoinOrganisationsID, o.OrganisationsID) AND u.CreatedBy = 'Public')
FROM   {[SchemaName]}.Organisations o
LEFT JOIN {[SchemaName]}.Public_Pages p ON p.OrganisationsID = o.OrganisationsID
LEFT JOIN {[SchemaName]}.Organisations j ON j.OrganisationsID = ISNULL(p.JoinOrganisationsID, o.OrganisationsID)
WHERE  EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))) d
               WHERE d.OrganisationsID = o.OrganisationsID);
