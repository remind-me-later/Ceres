# Instructions for AI Agents

*How-to guide: what an AI agent working on Ceres reads first, and where its
rules are.*

[CONTRIBUTING.md](CONTRIBUTING.md) is the development guide, and its rules
bind agents as they bind people. Read the parts your change touches: "Commit
Message Convention" before you commit, "Code Style" for the formatters and
linters a change must pass, and "Testing" for the checks that show a change
is done ("The proofs" when it touches ceres-core or ceres-netlist).
[README.md](README.md) says what Ceres is and how to build and run it.

In particular, every commit you create must follow the Conventional Commits
format described in `CONTRIBUTING.md` and must carry an `Assisted-by:` footer
naming the tool and, where known, the model (see "AI-Assisted Contributions"
there).

An agent that delegates work to subagents checks it with the scripts of
[verify/agents/](verify/agents/README.md), which also says what a
subagent's report must give.
