# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). At chapter 2 you can browse three sample notes and bookmark each one. The text lives in the source. Writing and saving come later.

## Read the notebook

Use Erlang/OTP 28, rebar3, Git and a network connection for the first build. While the project is private you need access to this repository.

```sh
git clone git@github.com:hegyessy/zev-notes.git folio
cd folio
bin/zev build
bin/zev test
bin/zev server --port 4000
```

Open [the notebook](http://127.0.0.1:4000/) and choose **Before the ferry**. Follow **← Notebook** to return. Type `q().` at the Erlang prompt to stop the server.

The project CLI and libraries come from Ze’ev 0.15.0. Leave `rebar.lock` in place to use the tested versions.

## Work through the chapters

For a particular checkpoint, clone the tag into a new folder. From your projects folder, run

```sh
git clone --branch chapter-01 git@github.com:hegyessy/zev-notes.git folio-01
cd folio-01
git switch -c my-notes
```

Use `chapter-02` and `folio-02` for the notebook index. The [chapter plan](https://github.com/hegyessy/zev/issues/111) tracks the app and its lessons.

The private `tutorial` branch carries the Ze’ev documentation site. To preview it alongside the app, run these commands from the app directory in another terminal.

```sh
git worktree add --detach ../folio-guide origin/tutorial
cd ../folio-guide/docs/site
bin/zev server --port 4080
```

Visit [the first chapter](http://127.0.0.1:4080/docs/folio-first). The website uses its own checkout. Your notebook continues to use the published packages.
