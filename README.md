# Agent-JUJU

Jira-driven QA agent for Yosi Health, packaged as Claude Code skills.

| Skill | What it does |
|---|---|
| [`agent-juju`](.claude/skills/agent-juju/SKILL.md) | End-to-end ticket QA: Jira → dev code diff → CMS/onboard config → practice selection from DB → test plan → intake → read-only DB push check → Athena check → report |
| [`athena-testdata`](.claude/skills/athena-testdata/SKILL.md) | Athena sandbox (practice 1959031) test data: patients, appointments, insurance, claims, privacy notice |

## Setup
1. Open Claude Code in this folder, or copy both skill folders into `%USERPROFILE%\.claude\skills\`.
2. Agent-JUJU: copy `agent-juju/env.example` to `%USERPROFILE%\.claude\agent-juju\.env` and fill in your own QA/preprod test logins.
3. athena-testdata: follow `athena-testdata/INSTALL.md` (client id in `.athena.env`, secret stored encrypted by `setup.ps1`).

QA and preprod only, never production. DB is read-only. Credentials never go in the repo.
