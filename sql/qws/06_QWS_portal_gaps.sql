/*  06_QWS_portal_gaps.sql  (QwikWins: what the portal reads that QWS's identity, copied from CFGC, does not have yet)

    Portal_Partner_Access: the organisation record's Partner access tab. QWS has no partner grants yet (CFGC's identity
    has none); the design gives Wayfinders access to their clients' results through them (docs/qwikwins-design.md,
    section 9). Until then this view has Athena-CE's columns and no rows, so the tab shows empty instead of failing.
    Safe to run again.
*/
SET NOCOUNT ON;
GO
CREATE OR ALTER VIEW QWS.Portal_Partner_Access
AS
--[Purpose : placeholder until QwikWins partner grants are built: Athena-CE's columns, no rows
--[1.0              24/11/26    Rab / Claude    Initial release
SELECT  Partner_AccessID = CAST(NULL AS nvarchar(20)), Partner = CAST(NULL AS varchar(80)), PartnerCode = CAST(NULL AS varchar(20)),
        OrganisationsID = CAST(NULL AS nvarchar(20)), Client = CAST(NULL AS varchar(80)), ClientCode = CAST(NULL AS varchar(20)),
        ClientOrganisationsID = CAST(NULL AS nvarchar(20)), UsersID = CAST(NULL AS nvarchar(20)), PersonName = CAST(NULL AS varchar(100)),
        UserID = CAST(NULL AS nvarchar(60)), JobTitle = CAST(NULL AS varchar(100)), AccessLevel = CAST(NULL AS varchar(10)),
        Expires = CAST(NULL AS datetime), GrantStatus = CAST(NULL AS varchar(18)), EffectiveLevel = CAST(NULL AS varchar(10)),
        GrantedBy = CAST(NULL AS varchar(100)), GrantedDate = CAST(NULL AS datetime), RevokedBy = CAST(NULL AS varchar(100)),
        RevokedDate = CAST(NULL AS datetime)
WHERE   1 = 0;
GO
