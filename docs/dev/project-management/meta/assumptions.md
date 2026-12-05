# PRD 00005 assumptions

- The human-readable outcome labels are `recovered` and `failed`; the PRD does not specify their exact values.
- The offline shell runs with `LC_ALL=C` to match Alpine's normal C locale and avoid macOS Unicode variable parsing.
- A simulated 60-second request represents a clock jump, testing deadline expiry independently of curl's five-second timeout.
