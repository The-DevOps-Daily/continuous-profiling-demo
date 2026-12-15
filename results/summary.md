# Summary (20 runs, 200 req/s, stamp cf21be3b2c94d0fd)

| cell | service cores | p50 ms | p99 ms | agent cores | agent mem peak MB |
|---|---|---|---|---|---|
| before/agent-off | 0.975 (min 0.902, max 1.041, n=5) | 4.41 (min 4.01, max 4.76, n=5) | 48.74 (min 19.02, max 122.68, n=5) | - | - |
| before/agent-on | 1.029 (min 0.870, max 1.140, n=5) | 4.82 (min 3.90, max 5.60, n=5) | 158.42 (min 26.52, max 509.39, n=5) | 0.021 (min 0.013, max 0.036, n=5) | 242 (min 171, max 346, n=5) |
| after/agent-off | 0.384 (min 0.350, max 0.414, n=5) | 1.91 (min 1.82, max 1.95, n=5) | 6.89 (min 5.58, max 8.74, n=5) | - | - |
| after/agent-on | 0.382 (min 0.321, max 0.429, n=5) | 1.91 (min 1.68, max 2.03, n=5) | 6.88 (min 4.71, max 9.37, n=5) | 0.018 (min 0.012, max 0.024, n=5) | 242 (min 171, max 346, n=5) |

Paired per-repetition differences (second minus first):

- fix_saving_cores_agent_off: -0.591 (min -0.653, max -0.528, n=5)
- fix_saving_cores_agent_on: -0.647 (min -0.767, max -0.550, n=5)
- fix_p99_change_ms_agent_off: -41.849 (min -116.241, max -12.149, n=5)
- agent_service_cores_delta_before: 0.054 (min -0.070, max 0.237, n=5)
- agent_service_cores_delta_after: -0.002 (min -0.068, max 0.041, n=5)
- agent_p99_delta_ms_before: 109.680 (min -18.215, max 490.182, n=5)
- agent_p99_delta_ms_after: -0.011 (min -2.154, max 2.930, n=5)
- agent_p50_delta_ms_before: 0.408 (min -0.279, max 1.405, n=5)
- agent_p50_delta_ms_after: 0.005 (min -0.239, max 0.100, n=5)
- fix_saving_pct_agent_off: 60.6%
