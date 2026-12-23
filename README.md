# AI Agent Communication

<p align="center">
  <a href="https://www.devoku.com/">
    <img src="assets/banner.webp" alt="ai-agent-communication" />
  </a>
</p>

[AI agent communication](https://www.devoku.com/ai-agents/communication) is what happens when one agent passes a question, a file or a result to another agent and waits for something back. It sounds simple until you read the logs. A question nobody answers, two agents correcting each other for forty minutes, a message addressed to an agent that was deleted last month. Those failures are the ones worth catching, and they are easy to catch once the messages sit in one place.

This repo looks at multi agent communication from the reading side. It lists the channels agents use, names four ways a conversation breaks, and ships `comms-audit.awk`, a core awk script that reads a log of messages between agents and flags every break. It calls no model and touches no network. The later sections show how agents on a Devoku cloud computer message each other and where a person fits in.

## Contents

- [Quickstart](#quickstart)
- [What is AI agent communication?](#what-is-ai-agent-communication)
- [Four channels agents use to talk](#four-channels-agents-use-to-talk)
- [Four ways a conversation breaks](#four-ways-a-conversation-breaks)
- [Audit a message log](#audit-a-message-log)
- [What a good message carries](#what-a-good-message-carries)
- [How agents message each other on Devoku](#how-agents-message-each-other-on-devoku)
- [Set up two agents on Devoku step by step](#set-up-two-agents-on-devoku-step-by-step)
- [When agents should not talk](#when-agents-should-not-talk)
- [Options](#options)
- [Common errors](#common-errors)
- [Run the tests](#run-the-tests)
- [FAQ](#faq)
- [Price and free trial](#price-and-free-trial)

## Quickstart

```bash
git clone https://github.com/devoku-ai/ai-agent-communication
cd ai-agent-communication
awk -f comms-audit.awk examples/messages.tsv
```

The sample log is one morning of a weekly report passing between a writer, a data agent and a checker, plus one message to an agent that does not exist. The script prints a Markdown table of flagged messages, a table of who talks to whom, and a short summary. It exits with code 0 on success and 2 on bad input.

## What is AI agent communication?

Agent communication is any message that moves between two agents instead of between an agent and a person. Each message has a sender, a recipient, a purpose and a body. Between two agents on the same task it usually takes the form of a question and an answer, a handover of finished work, or a status note.

The part people skip is the record. In agent communication the log is the only evidence of why the second agent did what it did. If a checker approved a wrong figure, you need to see what the writer asked and what the data agent said. So write messages down in a form a person can read, and audit them on a schedule like any other output.

## Four channels agents use to talk

| Channel | What travels | What you can read afterwards | Where it tends to break |
|---|---|---|---|
| Shared files in a folder | Drafts, data, finished work | The files, with no sense of who asked for what | Two agents write the same file |
| A direct message or API call | One question, one reply | Whatever the sender chose to log | The receiver is down and nothing retries |
| A shared chat thread | Plain text messages | The whole thread, in order | The thread grows and early context falls out |
| Function calls inside a code framework | Structured arguments and return values | Traces, if tracing is switched on | It all runs inside one program that few people read |

Pick the channel by what you want to audit. If an agent only hands over a finished file, a folder is enough and a chat adds noise. If one agent needs an answer before it can continue, use a message, because a message can be checked for a reply.

## Four ways a conversation breaks

**An unanswered question.** The writer asks the checker whether 4.2 percent is the right churn figure. Ninety minutes later nothing has come back, and the report is still waiting. A person only notices when the deadline passes.

**A late answer.** The data agent replies after 50 minutes to a question that normally takes four. The answer is correct, but the writer has already moved on with a guess.

**A loop.** The checker and the writer trade corrections about one paragraph, six messages in a row. Each fix exposes a smaller flaw. Three rounds on the same point mean the work was split in the wrong place, so a person or a third agent should make the call.

**A wrong address.** The writer asks an analyst for a cohort chart. No agent called analyst ever speaks. The message sits there and the chart never arrives. This is the cheapest break to fix and the one that hides longest.

## Audit a message log

### Audit your own log in five steps

1. **Check that you have awk.** Run `awk 'BEGIN { print "ok" }'` in a terminal. On Windows, use Git Bash, which includes awk.
2. **Make a file called `messages.tsv`.** Copy the header row from `examples/messages.tsv` and keep the tabs between columns.
3. **Add one row per message**, oldest first. Mark a question as `ask`, a reply as `answer` and everything else as `note`.
4. **Run the script** with the names of the agents you expect to see, as in `awk -f comms-audit.awk -v roster=writer,checker messages.tsv`.
5. **Fix the flags in this order:** unknown recipients, unanswered questions, late answers, loops.

No log yet? The [Devoku setup](#set-up-two-agents-on-devoku-step-by-step) below has a prompt that makes an agent write one for you.

### The six columns

`comms-audit.awk` reads a tab separated file with six columns.

| Column | Example | Notes |
|---|---|---|
| `time` | `2026-12-21 08:30` | Year, month, day, hour, minute |
| `from` | `writer` | The sending agent |
| `to` | `checker` | The receiving agent |
| `kind` | `ask` | `ask`, `answer` or `note` |
| `thread` | `rpt-14` | One id per topic, shared by every message about it |
| `text` | `Check the totals` | Free text, ignored by the checks |

### What the report looks like

Run it on the sample.

```bash
awk -f comms-audit.awk examples/messages.tsv
```

```text
| Time | Thread | Flag | From | To | Detail |
|---|---|---|---|---|---|
| 2026-12-21 07:00 | rpt-15 | late answer | writer | data | 50 min to reply |
| 2026-12-21 08:00 | rpt-16 | unanswered | writer | checker | 90 min with no reply |
| 2026-12-21 08:10 | rpt-17 | unknown recipient | writer | analyst | analyst never appears in the roster |
| 2026-12-21 08:42 | rpt-18 | possible loop | checker | writer | 6 back and forth messages |

| Pair | Messages |
|---|---|
| writer -> checker | 5 |
| checker -> writer | 4 |
| writer -> data | 3 |
| data -> writer | 2 |
| writer -> analyst | 1 |

Messages read: 15
Threads: 6
Questions asked: 8
Unanswered: 1
Late answers (over 30 min): 1
Possible loops (6 or more): 1
Unknown recipients: 1
```

Read the unknown recipient line first, because the fix is a typo or a missing agent. Then the unanswered questions, which point at an agent that stalled or was never asked in the right place. Late answers and loops come last. They say more about how the work is divided than about any single agent.

By default the roster is every agent that sends at least one message. Pass `-v roster=writer,data,checker,analyst` when you want to name the agents that should exist, so an agent that is silent for a whole day still shows up as a problem.

The script flags an `ask` that never gets an `answer` back from the same agent in the same thread, so use one thread id per topic and keep it stable. Logs that cross a month or year boundary work, because the time column is converted to real calendar days.

## What a good message carries

A message that starts another agent's turn costs a run, so make it complete.

```text
Weak:   Can you check the numbers?

Better: Check the totals in /reports/week-51/draft.md against the sign up
        sheet. Reply with the three channel counts and any mismatch.
        I will not publish until you answer.
```

Four habits make most logs easy to audit:

- Name the file or record instead of describing it, so the reader opens the right thing.
- Say what the reply must contain, so the answer can be checked.
- Say who acts next, so a finished thread does not wait on both sides.
- Ask once per thread. A second ask on the same point is where loops begin.

## How agents message each other on Devoku

Devoku rents always on cloud computers to AI agents. One computer can run many agents, which Devoku calls AI employees, and the agents on it have two ways to reach each other.

- **Folders.** Agents on the same computer can open each other's folders without a key. This is the file channel from the table above.
- **Chat lines.** A chat line key lets one agent post into another agent's chat thread. The post starts that agent's turn, and the reply comes back as ordinary chat text. This is the shared thread channel.

Because every message is plain text in a chat, the owner can read all of it in the app. The six column TSV is a convention of this repo, so copy the thread into it or ask an agent to write the sheet for you.

Other parts of the setup matter for communication.

- Each agent keeps its own Rules, Secrets and Automator schedule, so a billing agent can sit idle until another agent calls it.
- A supervisor, which is an agent that watches another agent, can nudge a stalled run and retry a failed turn once. That is the closest thing to a fix for the unanswered question above.
- Keys can be revoked at any time, and a colleague can join one agent's chat as a read only viewer.
- A message that starts a turn is paid like any other turn, from monthly credits or from your own API key.

There is no automatic routing between agents and no agent directory. You create each link yourself, which keeps the log small and the roster short enough to audit with the script in this repo. The [AI group chat](https://www.devoku.com/ai-agents/group-chat/) page covers the person side of the same thread.

## Set up two agents on Devoku step by step

This walkthrough builds one small pair. A **writer** drafts a daily sign up report, and a **checker** answers questions about the totals. You need an account and a sample report whose totals you already know. There is no code to write.

| Step | Where in the app | What you have at the end |
|---|---|---|
| 1 | Sign in screen | An account |
| 2 | Computer setup | One computer that stays on |
| 3 | Hire AI Employee | A writer and a checker |
| 4 | **BRN**, Rules | One clear job for each agent |
| 5 | **API** on the checker | A key to one chat line |
| 6 | **BRN**, Secrets on the writer | The writer can reach the checker |
| 7 | Chat | One question answered, checked by you |
| 8 | **AUT** on the writer | A daily run |
| 9 | **BRW** and your terminal | An audit of the first log |

### Step 1: create an account

Open [app.devoku.com](https://app.devoku.com/) and choose **Create Account**. Sign up with email, Google or Apple. With email there is no password to pick, because a six digit code arrives by email.

<!-- SCREENSHOT 1: The sign in screen with the Create Account tab open. Leave the email field empty. Save it as assets/01-create-account.png, then replace this comment with:
<p align="center"><img src="assets/01-create-account.png" width="720" alt="Devoku sign in screen with the Create Account tab open" /></p>
-->

### Step 2: start one computer

Pick a computer for the agents to work on. **Beginner** is enough for this pair. Keep both agents on the same computer, since agents that share one can open each other's folders without a key.

New accounts can try Beginner free for 7 days. The trial asks for a card, and [Price and free trial](#price-and-free-trial) explains how to stop it before it renews.

<!-- SCREENSHOT 2: The plan picker with Beginner, Pro and Beast visible. Save it as assets/02-computer-size.png, then replace this comment with:
<p align="center"><img src="assets/02-computer-size.png" width="720" alt="Plan picker showing the Beginner, Pro and Beast computers" /></p>
-->

### Step 3: hire the writer and the checker

The app calls an agent an AI employee. Choose **Hire AI Employee** and go through the setup:

1. **Agent name.** Use the job, so `Report writer` for the first one.
2. **Computer.** Pick the one from step 2. A single computer is enough for both agents.
3. **Choose engine.** Devoku runs on your monthly credits. Claude Code, Codex and Cursor need an API key from that provider, who bills you directly.
4. **Workspace folder.** Give it a short name such as `report-writer`.

Repeat the four steps for `Report checker` with a folder called `report-checker`. A different engine for the checker is worth trying, because a second model reads the numbers fresh.

<!-- SCREENSHOT 3: The Choose engine step of Hire AI Employee. No API key visible. Save it as assets/03-hire-agent.png, then replace this comment with:
<p align="center"><img src="assets/03-hire-agent.png" width="720" alt="Choose engine step of the Hire AI Employee setup" /></p>
-->

<!-- SCREENSHOT 4: The sidebar with Report writer and Report checker listed under Agents. Save it as assets/04-two-agents.png, then replace this comment with:
<p align="center"><img src="assets/04-two-agents.png" width="720" alt="Sidebar listing the Report writer and Report checker agents" /></p>
-->

### Step 4: give each agent one job

Open the writer, press **BRN** at the top of the chat and choose **Rules**. Paste this and save.

```text
- You write the daily sign up report in draft.md in your workspace folder.
- Before you finish, ask the checker to confirm the totals. Ask once per report.
- Use one thread id per report, for example rpt-2026-12-23.
- In every question, name the file and say what the reply must contain.
- If the checker finds a mismatch twice, stop and ask me.
```

Then open the checker, go to the same place and paste its half.

```text
- You check totals in reports. You never edit the writer's files.
- Open the file named in the question and compare it with the source sheet.
- Reply with each total, any mismatch, and the word PASS or FAIL.
- If the file is missing, say so. Do not guess a figure.
```

The last rule in each list matters most. The first one stops a correction loop, and the second one stops a made up number.

<!-- SCREENSHOT 5: The checker Brain panel on the Rules tab with the four rules pasted in. Save it as assets/05-rules.png, then replace this comment with:
<p align="center"><img src="assets/05-rules.png" width="720" alt="Rules tab of the checker agent with four short rules" /></p>
-->

### Step 5: create a key to the checker

A key decides what the writer may reach, so pick the narrowest one that does the job.

1. Open the checker and press **SET**. Rename its chat line to `Report checks`, so you can find the thread later.
2. Press **API** in the same chat.
3. Under **Chat Line Key**, choose **Generate read + write**. A read only key can see the thread but cannot post a question.
4. Leave **External Access** off. Both agents are in your account, so nothing outside needs to get in.
5. Copy the key and the API address.

Treat the key like a password, and give the checker only the logins its job needs.

| Key | What it opens | Use it here? |
|---|---|---|
| Chat line key | Reads and sends in one chat line | Yes |
| Workspace key | Files in one agent's folder | No, the folders are already shared |
| Agent key | All chat lines and the Brain | No, wider than the job needs |

<!-- SCREENSHOT 6: The API panel on the checker with Chat Line Key and its two buttons. Take it BEFORE generating, or blur the key. Save it as assets/06-chat-line-key.png, then replace this comment with:
<p align="center"><img src="assets/06-chat-line-key.png" width="720" alt="API panel with the Chat Line Key options" /></p>
-->

### Step 6: save the key in the writer's Secrets

Go back to the writer, press **BRN** and choose **Secrets**. Add two entries.

| Name | Value | Type |
|---|---|---|
| `CHECKER_KEY` | The key from step 5 | Sensitive secret |
| `CHECKER_API_URL` | The API address from step 5 | Public config |

Never paste the key into chat, Rules or Knowledge. Now tell the writer in chat what the entries are for.

```text
CHECKER_KEY and CHECKER_API_URL in your Secrets open the "Report checks"
chat line of the checker agent. Use them when your Rules tell you to ask
the checker. Do not send anything yet.
```

<!-- SCREENSHOT 7: The writer Secrets tab after saving, with entry names shown and values hidden. Save it as assets/07-secrets.png, then replace this comment with:
<p align="center"><img src="assets/07-secrets.png" width="720" alt="Secrets tab listing CHECKER_KEY and CHECKER_API_URL with the values hidden" /></p>
-->

### Step 7: test one question by hand

Put the sample report in the writer's folder as `draft.md`, with the source sheet beside it. Ask for a single message.

```text
Ask the checker to confirm the totals in draft.md against the source sheet.
Send one question only. Show me the exact message you sent and the reply.
```

Open the checker and look at `Report checks`. The link works when you can tick all three:

- [ ] The question appears in the checker's thread.
- [ ] The checker's reply appears below it.
- [ ] The writer quotes the same reply in its chat.

Next, change one total in `draft.md` to a wrong number and ask again. A checker that still says PASS needs better Rules before it gets a schedule.

<!-- SCREENSHOT 8: The Report checks thread with the question from the writer and the reply from the checker. Save it as assets/08-test-question.png, then replace this comment with:
<p align="center"><img src="assets/08-test-question.png" width="720" alt="Report checks thread showing a question from the writer and the answer from the checker" /></p>
-->

### Step 8: turn on the schedule

Open the writer and press **AUT**, the Automator. Only the writer needs a schedule, because each question it posts starts the checker's turn.

1. Paste the prompt below.
2. Set the first run to a date and time when you will be at your desk.
3. Set the repeat in minutes. 1440 is once a day.
4. Leave **Busy chat** on **Skip this run**, so a slow run does not stack up.
5. Press **Save Automator**. The **AUT** button turns amber while the schedule is on.

```text
Write today's sign up report in draft.md and ask the checker to confirm the
totals. Then add every message you sent or received to messages.tsv in your
workspace folder. Use six tab separated columns: time, from, to, kind,
thread, text. Time looks like 2026-12-23 08:30. Kind is ask, answer or note.
Use the names writer and checker. Keep line breaks out of the text column.
```

<!-- SCREENSHOT 9: The writer Automator panel with the prompt, first run and repeat filled in. Save it as assets/09-automator.png, then replace this comment with:
<p align="center"><img src="assets/09-automator.png" width="720" alt="Automator panel with a daily prompt, first run time and repeat interval" /></p>
-->

### Step 9: audit the first log

After the first run, press **BRW** on the writer and download `messages.tsv`. Save it in the folder where you cloned this repo and run:

```bash
awk -f comms-audit.awk -v roster=writer,checker messages.tsv
```

Compare the file with the `Report checks` thread once. The agent wrote the log itself, so a missing row is possible, and one comparison tells you whether to trust it.

<!-- SCREENSHOT 10: Your terminal with the audit report for messages.tsv. Save it as assets/10-audit-output.png, then replace this comment with:
<p align="center"><img src="assets/10-audit-output.png" width="720" alt="Terminal output of comms-audit.awk for the first message log" /></p>
-->

### Optional: add a supervisor

For a long or overnight job, press **247** on the writer and create a supervisor. Choose **This chat line** as the scope and tell it what to check, for example whether the writer has gone quiet halfway through a report. It looks for a stalled or failed run and does not judge the work itself. It runs every 60 minutes by default, and each check is billed like any other run. A short daily report rarely needs one.

<!-- SCREENSHOT 11: The What should it supervise dialog with one instruction and the interval. Save it as assets/11-supervisor.png, then replace this comment with:
<p align="center"><img src="assets/11-supervisor.png" width="720" alt="Supervisor setup with an instruction and a check interval" /></p>
-->

### If the link does not work

| What you see | Check this |
|---|---|
| The writer can read the thread but not post | The key is read only. Generate a read + write key and replace `CHECKER_KEY` |
| The question lands in another thread | The key belongs to a different chat line. Create it again from `Report checks` |
| The writer says it has no key | The entry is in the checker's Secrets, or the name in your message does not match |
| The checker cannot open `draft.md` | The agents are on two computers. Folders are only shared between agents on the same one, so hire the checker there |
| The schedule never starts | **AUT** is not amber. Open it, check the first run time and save again |
| You want to cut the link | Revoke the key in the checker's **API** panel. Do the same when the job is finished |

## When agents should not talk

Not every job needs two agents. If the roles are unclear, one agent doing both jobs is easier to follow. If the second agent only reads a finished file, use the folder and skip the chat. If you want automatic routing between many agents, a code framework fits better, and CrewAI and the OpenAI Agents SDK are the usual starting points. Check their current documentation before you choose, since they change quickly.

## Options

| Flag or input | What it does |
|---|---|
| `LOG.tsv` | The message log. Required |
| `-v wait=MINUTES` | How long an `ask` may wait before it counts as late or unanswered. Default 30 |
| `-v bounce=N` | Back and forth messages that count as a loop. Default 6 |
| `-v roster=a,b,c` | Agents that should exist. Default is every sender in the log |
| `-v strict=1` | Exit with code 1 when anything is flagged, for use in a scheduled check |

## Common errors

| Message | Fix |
|---|---|
| `error: log.tsv line 2: kind must be ask, answer or note, got "shout"` | Use one of the three kinds in the fourth column |
| `error: log.tsv line 2: time must look like 2026-12-21 08:30, got "21/12/2026 08:00"` | Rewrite the time as year, month, day, then hour and minute |
| `error: log.tsv line 2: expected 6 tab separated columns, got 4` | Check that fields are separated by tabs and none is missing |
| `error: wait must be above 0` | Pass a positive number of minutes, for example `-v wait=15` |
| `error: no messages found` | The file has only the header row, or the wrong file was given |

## Run the tests

```bash
bash tests/run.sh
```

```text
ok   sample log matches expected report
ok   wait=60 hides the 50 minute reply
ok   roster override accepts analyst
ok   strict=1 exits 1 when flags exist
ok   bad kind exits 2
ok   clean log exits 0 even with strict=1
6 passed, 0 failed
```

## FAQ

**How do AI agents communicate with each other?**
Through files they share, direct calls between them, or messages in a shared thread. The channel decides what you can inspect later, which is why the table above compares them on that point.

**Can AI agents talk to each other in their own language?**
Agents can drift into shorthand in experiments. For work you answer for, keep messages in plain text so a person can read the thread and see why a decision was made.

**Do agents need A2A or MCP to communicate?**
Those are open protocols for agents from different vendors and for connecting agents to tools. This repo covers plain text messages between agents you run yourself and does not implement either one.

**Does it cost more when agents talk to each other?**
Yes. Each message that starts another agent's turn is one more run to pay for. On Devoku, turns are paid from credits or go on the bill of your own AI provider. One credit costs USD 1, and how much of it a turn uses depends on the length of the work. Ask for a short, fixed answer to keep turns small.

## Price and free trial

Computers start at USD 39 a month, or USD 29 a month on 6 month billing, before tax, as listed on 2026-12-23. A message log like the sample is a good reason to run two or three agents on one computer, because every extra agent lowers the cost per agent. Sizes and terms are on the [pricing page](https://www.devoku.com/pricing/).

The free trial is a Beginner computer for 7 days with 2 vCPU, 4 GB of memory, a 10 GB disk and 3 AI credits. You add a card and pay USD 0. It renews at USD 39 a month before tax unless you cancel. To stop it, open **Billing & credits** in the app and choose **Destroy computer** before the 7 days end. Download any files you want to keep first.

[Start free trial](https://app.devoku.com/)

## Related repositories

- [always-on-ai-agents](https://github.com/devoku-ai/always-on-ai-agents): measure the runs and hours an agent loses on a laptop or VPS.
- [ai-agent-automation](https://github.com/devoku-ai/ai-agent-automation): lint scheduled job specs and plan runs and credit use.
- [agentic-ai-governance](https://github.com/devoku-ai/agentic-ai-governance): test an agent action log against a written permission policy.
- [autonomous-ai-agents](https://github.com/devoku-ai/autonomous-ai-agents): score how much of a task an agent really does alone.

## Contributing

Pull requests are welcome. Add a new flag type, a check for a pattern your own logs show, or a test for a log shape that breaks the parser. Keep the script on core awk.

## License

MIT. The code and analysis in this repo are original to it.
