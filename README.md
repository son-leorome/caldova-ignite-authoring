# Caldova Retail Ops: self-guided Ignite lab

> This fork includes the exercise 7 repair. To study the original failure, compare
> [the starting version](https://github.com/son-leorome/caldova-ignite-authoring/tree/264f2a02027d53a9c0e9a1dc9fabf50ca5c928c4)
> with `main`. The original exercise instructions below describe the starting version.

Caldova Retail Co. designs and sells gear for trail, camp, and everyday
adventure. This repository is the storefront and lightweight operations
dashboard our team uses to browse the product catalog, search for items,
review daily sales, and manage checkout and recommendations.

This is the **Azure SRE Agent** module of Microsoft Ignite LAB720. Deploy the
storefront (with a deliberately broken product search) in your own Azure
subscription, create and configure an Azure SRE Agent for it, investigate and
fix the failure, and build a cost review and a live health report.
You don't need a lab virtual machine or an event account.

`azd up` creates **only the broken lab environment** (web app and monitoring).
You create and configure the SRE Agent yourself in steps 2–4, the same way you
would for your own applications.

## 1. Fork the repository and deploy the lab

### Prerequisites

- A GitHub.com account that can create a fork and enable GitHub Actions with
  GitHub-hosted runners. Some enterprise-managed accounts require an
  organization-owned fork.
- [Git](https://git-scm.com/downloads), the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0),
  the [Azure Developer CLI (`azd`)](https://learn.microsoft.com/azure/developer/azure-developer-cli/install-azd),
  [GitHub CLI (`gh`)](https://cli.github.com/), and
  [PowerShell 7 (`pwsh`)](https://learn.microsoft.com/powershell/scripting/install/installing-powershell).
- An Azure subscription where you can create resource groups, register resource
  providers, and assign Azure roles. Use **Owner**, or **Contributor** plus
  **Role Based Access Control Administrator** at subscription scope. You also
  need quota for a Windows B1 App Service plan. Creating the agent in step 2
  needs **Role Based Access Control Administrator** or **User Access
  Administrator** so it can be granted access to the lab resource group.
- Network access to `*.azuresre.ai` and <https://sre.azure.com>.
- An Azure tenant that allows GitHub Actions OpenID Connect (OIDC) sign-in from
  your fork. Some corporate tenants allow only repositories in approved GitHub
  enterprises.

> [!IMPORTANT]
> This lab creates **billable resources**: `azd up` creates a Basic App Service
> plan, Application Insights availability tests, and Log Analytics. The SRE Agent
> you create in step 2 has an always-on charge. Use a dedicated lab environment,
> not a production resource group. Follow [cleanup](#cleanup) when you're done.

From a directory outside an existing Git checkout, sign in once, then fork,
clone, and deploy. If you already have a fork, clone it instead.

```powershell
gh auth login
azd auth login
gh repo fork puneetg1983/caldova-ignite-authoring --clone
cd caldova-ignite-authoring
azd up -e caldova-lab --location westus3
```

Choose your subscription when prompted. `azd up` creates `rg-caldova-lab`,
provisions the lab, publishes the storefront from your checkout, and links
GitHub Actions to your fork. There are no secrets, workflow variables, or
App Service deployment settings to enter manually. Choose a different
environment name if the resource group already exists. If Azure reports a
quota error, choose a region with Windows B1 quota in your subscription.

Use `azd env get-values` to find:

| Output | What to do with it |
| --- | --- |
| `SERVICE_WEB_ENDPOINT_URL` | Open the storefront. Use this exact URL; the hostname is generated. |
| `AZURE_RESOURCE_GROUP` | The lab resource group. Your SRE Agent will manage this group. |

Open the storefront, select **Catalog**, and confirm that browsing works.
Product-name search is deliberately broken. Leave it broken until exercise 7.

### How the fork deploys

After your initial deployment, **Deploy Caldova** runs when you merge to
your fork's `main`. It publishes the app and checks health, catalog browsing
and matching results for `jacket`. Infrastructure stays in place. Azure trusts a short-lived
GitHub token from your fork's `main` only, with deploy permission on the lab app.
You can also run the workflow manually under **Actions**, but you don't need
to run it before starting the lab. The initial `azd up` deploys locally; GitHub
Actions authentication is checked when the workflow runs.

If GitHub setup fails, check `gh auth status`, admin access to the fork, and
whether your organization's policy allows GitHub Actions and the default
OpenID Connect (OIDC) subject format. Rerun `azd up` to finish setup before
starting the investigation. For a local-only deployment
from an upstream clone, set `CALDOVA_SKIP_GITHUB=true` in your shell before
`azd up`. Without Actions, ship a local repair with `azd deploy web`.

If the workflow fails at Azure login with `AADSTS7002381`, your Azure tenant
doesn't allow OIDC from that fork. Use a fork in an approved GitHub enterprise,
or a subscription in a tenant that permits your fork. You can still complete
the lab without automatic deployment: apply the repair in your local checkout
and run `azd deploy web` using your Azure sign-in.

## 2. Create the SRE Agent

1. Sign in at <https://sre.azure.com> (or search for **Azure SRE Agent** in the
   [Azure portal](https://aka.ms/sreagent/portal)) using the Azure account that
   deployed the lab.
2. Select **Create** (or **+ New agent**).
3. Under **Project details**, choose the same subscription and a **new**
   resource group for the agent, for example `rg-caldova-sre`. Keep the agent
   separate from the lab resource group so you can delete them independently.
4. Under **Agent details**, enter a name such as `caldova-sre` and choose a
   [supported region](https://learn.microsoft.com/azure/sre-agent/supported-regions).
   The agent region doesn't need to match the lab region.
5. Select **Choose resource groups**, check only your lab resource group
   (`AZURE_RESOURCE_GROUP`, for example `rg-caldova-lab`), and select **Save**.
   Select the checkbox, not the group link. Don't add the subscription or other
   resource groups.
6. Select **Create** and wait for the deployment to finish (a few minutes),
   then open the agent.

If the create fails with an authorization error, ask a subscription owner for
**Role Based Access Control Administrator** or **User Access Administrator**.
See [Create an agent](https://learn.microsoft.com/azure/sre-agent/usage) for
details.

## 3. Configure the agent's Azure resources and logs

When the agent opens, keep **Quickstart** open in the context wizard. If it has
closed, look for **Operations hub > Overview > Complete setup**.

1. Under **Azure resources > Show details**, check that the managed scope is
   only your lab resource group.
2. Under **Logs**, select **+** and connect **Application Insights**, choosing
   `caldova-insights-…` in the lab resource group. Then connect **Log
   Analytics**, choosing `caldova-logs-…`. Approve the access the wizard asks
   for. Confirm both appear under **Logs > Show details**.

Resource scope tells the agent what it can inspect; logs tell it what actually
happened. Browse the app to generate traffic, and allow a few minutes for
telemetry to arrive.

## 4. Configure source context: connect your fork

In the context wizard, select **Code > + > GitHub**. Paste your fork's GitHub URL,
not the upstream URL. Choose **OAuth**, select **Sign in to GitHub**, and review
and authorize the connection with your GitHub account. Select the fork under
**Add repositories**, save, and confirm it appears under **Code > Show details**.
If the wizard is already closed, look under **Build + setup > Code Access**.

Code Access lets the agent read source. It does not automatically grant it
permission to open pull requests. Use a
[GitHub connector](https://learn.microsoft.com/azure/sre-agent/github-connector)
if you want the agent to open a PR and your account policy allows it, or apply
the proposed patch yourself. Approve only operations on the lab fork.

## 5. Review the Getting started thread

Select **Done and go to agent**. Review the **Getting started** thread, the
application summary, architecture, and health findings. Answer the agent's
questions. If no onboarding thread appears, start a new chat and ask:

```text
What is this app about, and what can customers do with it?
```

Spend up to five minutes here. If the agent is still answering, move to an
independent exercise and come back. Don't submit duplicate requests.

## 6. Inspect the web app configuration

Select **New chat** rather than reusing the onboarding thread:

```text
List the configuration of the Caldova App Service and provide the full HTTPS link to its website.
```

Review the settings and open the URL in another browser tab. Bookmark it.
If the agent doesn't provide a working link, use `SERVICE_WEB_ENDPOINT_URL` or
open the **App Service** (not the plan) in Azure Portal and use **Overview >
Default domain**.

## 7. Debug the product-search failure

1. On the storefront, open **Catalog** and browse a page of products. Under
   **Search by product name**, enter `jacket`. The app should show **500 -
   Search failed** even though browsing works.

   ![Product-name search fails while catalog browsing works](docs/lab-screenshots/search-failure.png)

2. In a new agent chat, ask:

   ```text
   Product search fails with HTTP 500, but browsing works. Find out why using telemetry and the source in my fork. Propose a fix for the lab and explain how to verify that searching for jacket returns products. Don't change resources without my review.
   ```

3. Follow the investigation. If the agent proposes a code change, review the
   patch, apply it in your fork (or review its PR), and merge it into the
   fork's `main`. Wait for **Deploy Caldova** to succeed. If the agent proposes
   a configuration-only mitigation, review it and apply it only to your lab.
   Don't run `azd up` to ship a fix; provisioning reapplies the original lab settings.
4. Refresh the storefront. Repeat the same `jacket` search and confirm it
   returns **matching products**, not merely a successful HTTP status or an
   empty result. Browse the catalog again. A PR or a green health endpoint
   alone does not prove recovery.

<details>
<summary>Stuck after investigating? Show the cause and a configuration-only recovery</summary>

`Catalog__AsOfDate` is set to `2026-12-15`, which selects a staged search index
wave whose product list is not built. Browsing uses a separate data file. As a
temporary mitigation, in the lab App Service's **Environment variables > App
settings**, change `Catalog__AsOfDate` to `2026-11-01`, save, and allow the app
to restart. Repeat the search. Don't simply remove the setting: today's date
could still select the staged wave. A code fix should handle an incomplete wave
without returning an empty result in place of the existing usable index.

</details>

Before moving on, explain in one sentence what failed and how your change
restored search. If deployment is still running, start exercise 8 or 9 and
return to verify recovery.

## 8. Schedule a weekly cost review

Create a new chat and send:

```text
Create a weekly scheduled task called "Weekly Caldova cost review" and run it once now. Review costs for my lab resource group, forecast next month, and recommend savings. Produce a self-contained HTML slide deck with charts, tables, and clear visuals for cost drivers, forecasts, and savings. Use available data, label estimates and assumptions, and do not change any Azure resources.
```

Answer the agent's questions. While the task is being created, start exercise 9.
Once creation is confirmed, check **Automation > Weekly Caldova cost review**.
If no run has started or is pending, select **Run task now** once. Open the
latest **execution thread**, which is separate from the chat that created the
task, then download and open the HTML result in your browser. A newly deployed
lab may have little cost history or limited billing visibility; check that the
report labels estimates and missing data instead of making up costs.

## 9. Create a live traffic and health report

1. Select **Live reports > + New report > Enter a custom response** and send:

   ```text
   Create a live report called "Caldova Traffic and Health" using 24 hours of connected telemetry. Before the metric cards, draw a dependency graph using Azure service SVG icons inside circular health-colored rings, not text-only rectangles. Include a legend; label unknown health and inferred connections. Where supported, make nodes clickable for service health and metrics/logs; do not invent links. Below, show request counts, failure rate, response times, top requested/failing URLs, and geography where available. Use interactive charts and filters where supported, use a responsive layout, label missing data, and keep it read-only.
   ```

2. Answer follow-up questions. Review the save approval and allow only the
   expected read-only telemetry tools. While the report is being saved, return
   to the cost task or finish verifying the search fix.
3. Open **Live reports > Caldova Traffic and Health**. Check the dependency
   graph and legend, then try any node drill-downs and chart filters. Details can
   appear below the graph. Note any unsupported interactions rather than assuming
   they're wired up. Use **Open authoring thread** to refine the existing report,
   not create a duplicate.

   ![Example report with dependency and traffic views](docs/lab-screenshots/livereport-top.png)

If charts are empty, browse and search the app and wait for ingestion. Health
rings reflect observed telemetry, not a separate Azure Resource Health check.
The 24-hour view can still show earlier failures after you fix search. Use new
requests to verify recovery.

## 10. Review agent usage and its active-flow limit

1. Open **Build + setup > Monitor > Agent consumption** (or **Settings >
   Agent consumption** in the earlier navigation). Locate **Monthly AAU
   limit** and active-flow usage. AAUs are Agent Activity Units.
2. Open **Change AAU allocation** to inspect the allowance, then **Cancel**
   without changing it. This controls the agent's active work, not Azure
   infrastructure costs or the separate fixed always-on charge.
3. Compare daily and total use, the **Chats** and **Scheduled tasks** views,
   and thread-level usage. Open a completed execution thread to see the steps,
   approvals, and result. Clear filters and refresh if a run is missing; usage
   can lag. If you can't access this page, see
   [Monitor agent usage](https://learn.microsoft.com/azure/sre-agent/monitor-agent-usage).

When the active-flow limit is reached, chat and actions stop until allowance is
available again. The fixed charge continues while the agent exists.

## 11. Explore more capabilities (optional)

- **Scope and logs:** Reopen the setup wizard and inspect other scope and log
  connector options without adding access.
- **App Service Health check:** Ask the agent to inspect the current setting
  and explain how `/api/health` differs from verifying product search. Don't
  approve a write.
- **Live Report versions and sharing:** Open the version picker. Versions
  preserve layout and configuration, not historical telemetry. Try **Copy link
  to report**; sharing a link doesn't grant access.
- **Detailed usage:** Filter **Consumption by thread**, open a completed run,
  and use **Download** to export the filtered rows. Leave the allowance unchanged
  unless you're intentionally changing your own budget.
- **Agent Canvas and Skill Builder:** Explore the builder and draft a reusable
  web-service troubleshooting skill. Ask it to cover errors, latency, timeouts,
  DNS/TLS, dependencies, recent changes, and user-visible recovery. Review before
  creating or trying it; it shouldn't change application resources. A custom
  agent can use that skill as a focused specialist.
- **Connectors, tools, policies, and hooks:** A connector supplies authenticated
  access, a tool performs an operation, a policy decides when it can run, and
  a hook runs configured logic at a lifecycle point. Inspect the options; don't
  broaden the lab's access.
- **Incidents and triggers:** Inspect **Incidents > Triggers + response plans**.
  An incident connection supplies alerts, a response plan routes them to the
  appropriate specialist, and an HTTP trigger starts a workflow from an external
  call. This setup doesn't connect an external incident platform. Keep callback
  URLs private and don't add credentials just to explore the options.

## Finish and clean up

Before finishing, verify that `jacket` returns matching products and catalog
browsing still works, you've opened the cost review's HTML result, you've used
the live report and any available drill-downs, and you can explain which costs
the AAU limit does and does not control.

### Cleanup

From the same clone, select the lab environment and run:

```powershell
azd env select caldova-lab
azd down
```

Review the resource group before confirming deletion. Use the environment name
you actually deployed. `azd down` doesn't delete the agent you created: delete
it (or its resource group, for example `rg-caldova-sre`) in the Azure portal to
stop its always-on charge. Check that both resource groups are gone. Remove the fork's deployment setting with
`gh variable delete CALDOVA_DEPLOYMENT --repo YOUR-GITHUB-OWNER/caldova-ignite-authoring`.
If you connected GitHub just for this exercise, review and revoke the unused
authorization in GitHub. Keep the fork if you want to retain your repair.

---

## Architecture

- **Backend**: ASP.NET Core Web API (C#, `net8.0`), minimal APIs.
- **Frontend**: Static HTML/CSS/JS served from `wwwroot/`, calling the
  backend's JSON endpoints.
- Both are hosted together as a single ASP.NET Core app.

## Running locally

```powershell
dotnet run
```

Then open `http://localhost:5000` (or the URL printed on startup).
To reproduce the lab failure locally, set `Catalog__AsOfDate` to `2026-12-15`
before running the app.

To test the fork setup without making Azure or GitHub changes, run
`pwsh -NoProfile -File tests\configure-fork.tests.ps1`.

## Features

- **Catalog** — browse the full product catalog in a paginated table, or
  search for a product by name.
- **Checkout** — view a simulated order confirmation.
- **Reports** — daily sales summaries.
- **Recommendations** — personalized product suggestions for a given
  customer.
- **About / Contact** — general store information.

## API endpoints

| Route                                   | Description                          |
|------------------------------------------|----------------------------------------|
| `GET /api/health`                        | Liveness check                        |
| `GET /api/status`                        | Uptime and runtime info               |
| `GET /api/checkout`                      | Simulated checkout                    |
| `GET /api/search?page=`                  | Paginated catalog browse              |
| `GET /api/search/by-name?name=&page=`    | Search the catalog by product name    |
| `GET /api/reports?day=`                  | Daily sales report (1=Mon ... 7=Sun)  |
| `GET /api/recommendations?customerId=`   | Personalized recommendations          |
| `GET /api/ping`                          | Simple liveness/load endpoint         |
| `GET /api/version`                       | Service/runtime version info          |
| `GET /api/store-locator?zip=`            | Nearby store lookup                   |
| `GET /api/inventory-summary`             | Warehouse inventory summary           |

## About Azure SRE Agent

[Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/) is an
AI-powered reliability assistant that helps teams keep their applications
healthy with far less manual effort. It continuously monitors your Azure
resources, investigates issues using logs, metrics, and source code, identifies
root causes, and recommends or applies mitigations with your approval. By
automating routine diagnostics, alert triage, and operational tasks, it helps
teams move toward a **zero-ops** model, so engineers can spend less time
firefighting and more time building.

## About the lab

The walkthrough above is adapted from Microsoft's Ignite LAB720
[SRE Agent guide](https://github.com/microsoft/ignite26-LAB720/blob/main/instructions/sre-agent.md)
under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). This
adaptation uses your own accounts, adds Azure deployment and cleanup, and
replaces the original lab VM and repository import with a GitHub fork.

This lab was created by **Puneet Gupta** (Principal Software Engineer) and
**Shamir Abdul Aziz** (Principal Product Manager), with help from Azure SRE Agent.

- [Puneet Gupta](https://www.linkedin.com/in/meetpuneetg)
- [Shamir Abdul Aziz](https://www.linkedin.com/in/meetshamir/)

We'd love to hear how you're using Azure SRE Agent. If you're planning to
adopt it or would like guidance on setting it up for your own environment,
please reach out to us on LinkedIn. We're happy to help you get started.

### Repeat the staged release on this fork

1. Push the candidate to `staging`. Its Azure identity can deploy only to the staging app. Use a pull request from `staging` to `main`.
2. Open **Actions → Deploy Caldova → Deploy staging**. Check the app health, catalog, ordinary search and a search for `jacket` with two spaces on each side. Both searches should find matching products.
3. Inspect the candidate and the test evidence. In **Review deployments**, approve or reject `production-review`. Approval permits the merge. It does not send traffic or deploy code by itself.
4. Merge the tested PR into `main`. The push starts the production job using the original Azure identity. Check the deployment, repeat both searches and compare the two sites' `/release.txt` values. These identify the source tree. Each job builds its own ZIP.
5. To undo a production release, revert the change through staging and review again. Switching a simulated cohort back to blue does not undo a production deployment.

The staging app shares the existing Windows plan. Provision it separately with `infra/staging.bicep` using the existing plan name and the fork's OIDC subject for `refs/heads/staging`. Configure `CALDOVA_STAGING` with the same shape as `CALDOVA_DEPLOYMENT`, using the staging app, URL and dedicated identity. The review environment requires a named reviewer. This single-account lab allows self-review. Use an independent reviewer for a real separation of duties.
