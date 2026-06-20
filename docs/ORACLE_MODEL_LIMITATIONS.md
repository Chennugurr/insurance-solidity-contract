# Oracle Model Limitations

This protocol is oracle-agnostic, but each adapter has its own trust model.

- Manual oracle is trusted and should not be used for public production coverage.
- Chainlink adapter only reflects the latest feed value, not historical feed values across an entire coverage window.
- Keeper-recorded Chainlink products reduce the historical-window issue, but depend on keeper uptime and timely recording.
- A real deployment should monitor missed keeper calls and have a documented incident path for oracle outages.
