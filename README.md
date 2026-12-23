<p align="center">
  <img src="assets/dark/icon.svg" alt="Tagflow" width="80" height="80" />
</p>

<h1 align="center">Tagflow</h1>

<p align="center">A typed rich content document for Dart, rendered natively in Flutter.</p>

<p align="center">
  <a href="https://github.com/karyalabs/tagflow/actions/workflows/ci.yml"><img src="https://github.com/karyalabs/tagflow/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
</p>

> **Rebuild in progress.** This branch is the ground-up `1.0` rebuild. If you
> use `0.0.x`, follow the [stable branch](https://github.com/karyalabs/tagflow/tree/stable).
>
> Coming from `0.0.x` or `1.0.0-beta`? Read
> [Migrating to tagflow 1.0](docs/migrating-to-1.0.md): when to move, how to
> install from git, and what changes. On the beta, pin the exact version now.

## Packages

- [`tagflow`](packages/tagflow): pure Dart. The sealed block and span model,
  its JSON wire format, the content policy, and the Markdown (with streaming)
  and HTML adapters.
- [`tagflow_flutter`](packages/tagflow_flutter): `TagflowView`, the component
  registry, a typed theme, semantics for every block, and a text field to
  write Markdown in.
- [`tagflow_kata`](packages/tagflow_kata): reads documents block by block
  on a kata cursor, with links, tasks, disclosures and copy buttons as
  targets.
- [`tagflow_math`](packages/tagflow_math): LaTeX math as native widgets,
  with the KaTeX fonts and a spoken form for screen readers.

```dart
TagflowView(
  document: const MarkdownAdapter().parse(answer),
  onLink: launchUrl,
)
```

To see it all working, run the
[example app](packages/tagflow_flutter/example): a live Markdown editor, a
streamed AI answer with math, a page built in Dart, an HTML article, a whole
book and the keyboard reader, in three looks, with no Material or Cupertino.

```bash
cd packages/tagflow_flutter/example && flutter run -d chrome
```

Contributor guide: [AGENTS.md](AGENTS.md).

## License

MIT. See [LICENSE](LICENSE).
