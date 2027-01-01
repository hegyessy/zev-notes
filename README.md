# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). The first chapter renders a single read-only note from Erlang. All text in this checkpoint is sample data committed to Git.

## Run chapter 1

Use Erlang/OTP 28, rebar3 and a network connection for the first build. From the directory containing this README, run

```sh
bin/zev build
bin/zev test
bin/zev server --port 4000
```

Open [the first note](http://127.0.0.1:4000/). Expect **Before the ferry** and a short packing reminder. Type `q().` at the Erlang prompt to stop the server.

The project CLI and libraries come from Ze’ev 0.15.0. Keep `rebar.lock` when cloning. You can use the project launcher without a separate Ze’ev checkout.

Follow the [chapter plan](https://github.com/hegyessy/zev/issues/111). The tutorial calls the app folder `folio/`. GitHub names a default clone `zev-notes/`. Run the same commands from either folder.
