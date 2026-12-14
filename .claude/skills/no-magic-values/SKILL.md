---
name: no-magic-values
description: "Use when writing or extending code: hard-coded strings or numbers that repeat more than twice and serve the same general purpose should become named constants instead of magic values."
---

# Avoid magic values - use named constants

Use when writing or extending code in any language.

Do not apply this skill when translating an existing project from one language to another,
unless the user asks for it - a port should keep the source project's literals where they are.

## Rule

If a hard-coded string, number, or other literal is repeated **more than twice** and each
occurrence serves the same general purpose, and it is reasonable to name it, declare it as a
constant and use the constant instead.

Don't overuse magic values.

Do not go the other way either: a literal used once or twice, or the same number used for
unrelated reasons in different places, is fine as-is - naming it adds noise without adding
meaning.

## Guidelines

- Put the constant in the natural place for that language - module-level `const` / `static
  final` / class constant / `#define`-equivalent - close to the code that uses it.
- Name it after what it *means*, not after its value (`MAX_RETRIES`, not `THREE`).
- Repeated literals that mean different things stay separate constants, even when the values
  happen to be equal.

Example - before:

```python
if len(chunk) > 4096:
    ...
buf = bytearray(4096)
read_exact(f, 4096)
```

after:

```python
CHUNK_SIZE = 4096

if len(chunk) > CHUNK_SIZE:
    ...
buf = bytearray(CHUNK_SIZE)
read_exact(f, CHUNK_SIZE)
```

## Examples how to apply

User prompt examples that should use this skill:

```text
Add a parser for this file format.
```

```text
Extend this module with the new export step.
```

Expected application:

- Extract literals repeated more than twice for the same purpose into named constants.
- Leave one-off and unrelated literals alone.
