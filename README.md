# Systems of Intelligence Hackathon

A starter repository for teams participating in the [Systems of Intelligence hackathon](https://mntnview-hack.durableintel.com/). Use this template to give your team a shared workspace for collaboration, code, infrastructure, and project documentation.

Select **Use this template** on GitHub to create your team's repository, then invite your teammates as collaborators. GitHub repository access is separate from the Azure access configured below.

## Table of contents

Follow these procedures in order. The original Azure trial owner completes Procedures 1 and 2; team members then use their assigned Entra accounts for Procedures 3 and 4.

| Procedure | What it covers |
|---|---|
| [1. Sign up for a free Azure account](<Proc1 - Free Azure Trial.md>) | Create the team's Azure trial and record its subscription and tenant IDs. |
| [2. Create team accounts and assign group access](<Proc2 - Invite Teammates.md>) | Run the Bash or PowerShell setup script to create five Entra users, the Azure Admin group, `hack-rg`, and its Owner and SandboxGroup Data Owner assignments. Includes a manual alternative. |
| [3. Recommended Azure services](<Proc3 - Recommended Azure Services.md>) | Choose services, configure service-specific data access, and assign managed-identity permissions. |
| [4. Set up MCP servers for AI agents](<Proc4 - Recommended MCP Server Setup.md>) | Connect Microsoft Learn and Azure MCP servers in supported clients. |

## Included tooling

Run **one** of the equivalent team setup scripts locally or in the optional dev container. Procedure 2 lists the local prerequisites: PowerShell 7.3+ and Azure CLI, or Bash 4+, Azure CLI, `jq`, and `openssl`. On Windows, the Git Bash entry point uses PowerShell for Windows-safe credential storage.

The `.devcontainer\devcontainer.json` configuration provides an optional Linux environment with Azure CLI, Bicep, and PowerShell; follow Procedure 2 to open it in VS Code if preferred.

- **Bash:** `scripts\bootstrap-team.sh`
- **PowerShell:** `scripts\bootstrap-team.ps1`

The original trial owner runs the setup script once for the team. Participants should not each rerun it. Node.js/npm and MCP clients are not included; use an IT-approved environment for the MCP setup in Procedure 4.

## Collaborate safely

Keep application code, infrastructure definitions, and shared instructions in your team's repository. Never commit passwords, tokens, Azure credentials, database data, or container image exports. The setup scripts save initial credentials outside the workspace; import them into an approved password manager and distribute only each participant's own credentials. For container runs, import credentials before rebuilding the container.

The `.gitignore` excludes common local state and sensitive files, but it does not replace reviewing changes before committing. After the event, follow the cleanup guidance in Procedures 2 and 3 to remove Azure resources and temporary team identities.
