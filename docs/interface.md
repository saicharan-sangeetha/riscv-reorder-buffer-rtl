# Interface contract

Sample all handshakes on rising clock edges. Assert synchronous active-high `rst` for at least one rising edge before use.

| Port group | Interpretation |
| --- | --- |
| `issue_valid`, `issue_ready` | When both are high, capture `issue_rd` and remember `issue_tag` for writeback. |
| `wb_valid`, `wb_tag`, `wb_data` | Complete the tagged live slot. The first result wins. |
| `retire_valid`, `retire_ready` | Both must be high to consume `retire_rd` and `retire_data`. Ignore payload when valid is low. |
| `occupancy` | Number of live entries, including completed ones waiting to retire. |

The head and tail use two bits each. A separate three-bit count distinguishes a full ring from an empty one. When the consumer applies backpressure, dispatch may continue until the queue fills.

A tag identifies a physical slot, so a late response for a previous occupant could complete a later instruction incorrectly. A design that allows speculative flushes needs response cancellation or a generation check before it can reuse a slot.
