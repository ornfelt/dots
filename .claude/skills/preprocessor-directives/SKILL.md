---
name: preprocessor-directives
description: "Use when asked to add a preprocessor directive / preprocessor definition / conditional compilation flag. C, C++ and C# support them directly; Rust uses cargo features, Go uses build tags, and languages without them (Java, Python, ...) get a static/const class holding the equivalent flags."
---

# Preprocessor directives and their per-language equivalents

Use when asked to add a preprocessor directive, preprocessor definition, or any equivalent
compile-time / build-time switch.

This is the one generic skill that **also** applies while translating a project from one
language to another - the other generic skills do not.

## Per-language mapping

| Language | Use |
| --- | --- |
| C, C++, C# | Real preprocessor directives - add them directly (`#define`, `#if`, `#endif`). |
| Rust | Cargo features / feature flags (`[features]` in `Cargo.toml`, `#[cfg(feature = "...")]`). |
| Go | Build tags (`//go:build ...`). |
| Java, Python, and other languages with no preprocessor or build-flag equivalent | A static/const class holding the flags. |

## Languages without a preprocessor

Create a single static class (or module) that holds static/const variables mimicking the
preprocessor definitions, and check those variables from that class instead of using
conditional compilation.

Java:

```java
public final class BuildConfig {
    public static final boolean DEBUG_LOGGING = false;
    public static final boolean USE_NATIVE_PATHFINDING = true;

    private BuildConfig() {}
}
```

```java
if (BuildConfig.DEBUG_LOGGING) {
    Log.debug("...");
}
```

Python:

```python
class BuildConfig:
    DEBUG_LOGGING = False
    USE_NATIVE_PATHFINDING = True
```

```python
if BuildConfig.DEBUG_LOGGING:
    log.debug("...")
```

Keep the flag names the same as the original directive names where reasonable, so the two
sides stay easy to cross-reference.

## Examples how to apply

User prompt examples that should use this skill:

```text
Add a preprocessor definition that turns the extra validation on and off.
```

```text
Put this code behind a compile-time flag.
```

```text
The C# side has #if DEBUG_LOGGING - do the same in the Go port.
```

Expected application:

- Pick the mechanism from the table above based on the target language.
- For languages without one, add / extend a single static const class rather than scattering flags.
- Keep flag names aligned with the original directives.
