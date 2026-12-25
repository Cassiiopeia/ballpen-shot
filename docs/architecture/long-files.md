# Long files (#450)

The hard limit is 500 lines per file under `lib/`, enforced by `test/architecture/file_length_rules_test.dart`.
Over 300 lines is a signal to look at the file, not a failure. Line counts are not kept here because they go stale:

```sh
find lib -name '*.dart' ! -path 'lib/l10n/*' | xargs wc -l | awk '$1 > 300 && $2 != "total"' | sort -rn
```

Split only by responsibility. Keep these as one piece unless there is a design reason:

- Numeric algorithms tuned on field videos (`rest_ball_event_finder.dart`, `flight_dot_scanner.dart`, `ball_flight_chain_extender.dart`): behavior must stay bit-identical
- `ball_flight.dart`: core model with saved-format compatibility (old files must still load)
- Single ordered pipelines and state machines: splitting state transitions across files hides the order of changes
