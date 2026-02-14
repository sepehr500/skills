# Skills

Custom [Claude Code](https://docs.anthropic.com/en/docs/claude-code) skills for extending agent capabilities.

## Installation

```bash
# Install all skills
pnpx skills add sepehr500/skills

# Install a specific skill
pnpx skills add sepehr500/skills --skill reclaim

# List available skills
pnpx skills add sepehr500/skills --list
```

## Available Skills

| Skill | Description |
|-------|-------------|
| [latex-report](skills/latex-report/) | Convert markdown or text content to a professionally formatted LaTeX PDF report |
| [reclaim](skills/reclaim/) | Interact with Reclaim.ai calendar intelligence API to manage smart meetings, habits, tasks, and scheduling |
| [slack](skills/slack/) | Read and send Slack messages on your behalf - check messages, respond, download/upload files |

## License

[MIT](LICENSE)
