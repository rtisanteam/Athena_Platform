# ISO/IEC 27001:2022 playbook source

Source for `..\02_ACE_load_ISO27001_2022_library.sql`, which loads the playbook into `ACE.Playbooks_Library*`.
Edit the text files here, regenerate, then run the load script with a new version.

| File | Contents |
|---|---|
| `iso27001_data.txt` | One line per question: `Ref|Title|Responsible|Question|Evidence guidance` |
| `iso27001_plain.txt` | One line per question: `Ref|Plain-English question` |
| `gen_load_sql.ps1` | Validates both files and writes the load script |

Fields are separated by `|`, so don't use `|` in the text. Write apostrophes as normal; the generator escapes them for SQL.

## Where each field goes

| Field | Column | Max length |
|---|---|---|
| Ref (e.g. `4.1`, `6.1.3.d`, `A.5.7`) | `pbqQNumber` | 10 |
| Title | `pbqSubSection` | 60 |
| Responsible | `…_Workflows.pbqwResponsible` | 20 |
| Question | `pbqQuestion` | 400 |
| Evidence guidance | `pbqQuestionDescription` | 400 |
| Plain-English question | `pbqQuestionPlain` | 600 |

The generator works out the rest from the reference:

- **Section** (`pbqSection`): the clause number (`4`–`10`) or Annex A theme (`A.5`–`A.8`), using the names in the script.
- **Category**: `ISMS Requirement` for clauses; `Organizational`, `People`, `Physical` or `Technological` for Annex A.
- **Response set**: `Conformity` for clauses (3 answers); `Implementation` for Annex A (4 answers, including Not applicable).
- **Answers and scores** come from the `Keywords` choice lists `ResponseSet_Conformity` and `ResponseSet_Implementation`: the text, order, score (Fully = 100, Partially = 50, Not / Does not conform = 0, Not applicable has no score) and whether a comment or evidence is required. Each loaded answer is linked to its keyword, so change them with `ACE.Keywords_Manage 'SETCHOICE'` rather than in the generator.
- **Accountable**: `Top Management` for clauses; `CISO` for Annex A, unless the Responsible role is Top Management.
- **Communicated**: `ISMS Manager`, or `CISO` when the ISMS Manager is Responsible.
- **Informed**: `All Staff` for A.6 and for A.5.1, A.5.10 and A.7.7; `Top Management` otherwise.
- **Order** (`pbqQOrder`): line order in steps of 10.
- **Default group** (`pbqGroupName`): the department that answers the question in an ISO audit, from the Responsible role: Top Management → Executive, CISO / ISMS Manager → Security, Security Ops Lead → Security Operations, IT Manager → IT, Dev Lead → Development, HR Manager → HR, Facilities Manager → Facilities, Legal / DPO → Legal & Privacy, Procurement Lead → Procurement, BC Manager / PMO Lead → Operations, Internal Auditor → Internal Audit. A new Responsible role must be added to `$roleGroup` in the generator, which stops with an error otherwise. When an organisation copies the playbook, each question is assigned to that organisation's group of the same name.

The generator stops with an error if a field is too long, or if a reference is in one file but not the other.

## Regenerate and load

```powershell
powershell -ExecutionPolicy Bypass -File .\gen_load_sql.ps1
```

```bash
sqlcmd -S localhost\SQLEXPRESS -d Rtisan_Live -U AppLogin_ACE -P "<password>" -C -v pbVersion=1.1 -i ..\02_ACE_load_ISO27001_2022_library.sql
```

The load runs in one transaction and refuses a version that is already in the library.


