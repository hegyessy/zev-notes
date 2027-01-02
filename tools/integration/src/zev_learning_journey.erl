%% Build the chapter files cumulatively in one independently generated consumer.
-module(zev_learning_journey).
-export([check/3]).

check(Root, Work, Env0) ->
    Repository = zev_tool_registry:source(Root, Env0, ""),
    Version = zev_tool_distribution:metadata(Root, ["--current"], Env0),
    Journey = filename:join(Work, "journey"),
    ok = file:make_dir(Journey),
    Bundle = filename:join(Work, "installed CLI"),
    run([filename:join(Repository, "scripts/package_cli.sh"), Bundle], Repository, Env0),
    Env = [{"ZEV_DATABASE", false}, {"PATH", filename:join(Bundle, "bin") ++ ":" ++ os:getenv("PATH")} | Env0],
    folio(Root, Journey, Env, Version),
    bootstrap(Root, Journey, Env),
    App = filename:join(Journey, "fieldnotes"),
    commands(Root, "fieldnotes_hello_generate", App, Env),
    copy(Root, App, [{"hello_page", "src/fieldnotes_hello_page.erl"},
        {"hello_template", "priv/views/hello.mustache"}, {"test", "test/fieldnotes_hello_page_tests.erl"}]),
    checkpoint("start", App, Env, Version),
    commands(Root, "team_generate", App, Env),
    copy(Root, App, [{"team_page", "src/fieldnotes_team_page.erl"},
        {"team_basic_template", "priv/views/team.mustache"}, {"team_tests", "test/fieldnotes_team_page_tests.erl"}]),
    checkpoint("page data", App, Env, Version),
    prepare(Root, "components", App, Env),
    fixture(Root, App, "onboarding_components_tests.erl", "fieldnotes_components_tests.erl"),
    checkpoint("pages and components", App, Env, Version),
    case os:getenv("ZEV_LEARNING_VISUALS") of
        false -> ok;
        _ -> development_server(App, Env, fun(_, _, Base) ->
            ct:pal("~ts", [zev_tool_browser:run(Root, "learning_journey_test.ts", ["-A"], Root,
                [{"ZEV_TEST_BASE", Base}, {"ZEV_LEARNING_NATIVE", "1"} | Env], 90000)])
        end)
    end,
    Layout = zev_tool_files:read(filename:join(App, "priv/views/layouts/site.mustache")),
    commands(Root, "fieldnotes_live_generate", App, Env),
    Layout = zev_tool_files:read(filename:join(App, "priv/views/layouts/site.mustache")),
    CanonicalLive = zev_tool_guide:sample(Root, "live_greeting"),
    CanonicalLive = zev_tool_files:read(filename:join(App, "src/fieldnotes_greeting_live.erl")),
    checkpoint("live addition", App, Env, Version),
    development_server(App, Env, fun(_, Client, Base) ->
        Greeting = zev_tool_http:get(Client, Base ++ "/greeting"),
        [contains(Greeting, Text) || Text <- [~"data-zev-live", ~"Good things grow together.", ~"zev-live.js"]],
        1 = length(binary:matches(Greeting, ~"<!doctype html>")),
        contains(zev_tool_http:get(Client, Base ++ "/teams/gardeners"), ~"Neighborhood gardeners")
    end),
    commands(Root, "fieldnotes_forms_generate", App, Env),
    copy(Root, App, [{"fieldnotes_forms_app", "src/fieldnotes.erl"},
        {"form_page", "src/fieldnotes_preferences_page.erl"}, {"form_template", "priv/views/preferences.mustache"},
        {"form_tests", "test/fieldnotes_preferences_page_tests.erl"}]),
    checkpoint("protected form", App, Env, Version),
    commands(Root, "fieldnotes_records_generate", App, Env),
    false = filelib:is_file(filename:join(App, "data/development.sqlite3")),
    commands(Root, "fieldnotes_records_setup", App, Env),
    pins(App, Version),
    true = filelib:is_file(filename:join(App, "data/development.sqlite3")),
    run(["bin/zev", "db", "setup", "--offline"], App, Env),
    development_server(App, Env, fun(Server, Client, Base) ->
        [contains(zev_tool_http:get(Client, Base ++ Path), Text) || {Path, Text} <-
            [{"/members", ~"member records"}, {"/members/new", ~"Create member"},
             {"/books", ~"book records"}, {"/books/new", ~"Create book"},
             {"/greeting", ~"data-zev-live"}, {"/preferences", ~"Your display name"}]],
        member_shell(Root, Server, Base, Env)
    end),
    ct:pal("Passed Fieldnotes checkpoint: both generated resources and explicit repeatable setup."),
    copy(Root, App, [{"fieldnotes_sessions_app", "src/fieldnotes.erl"},
        {"sessions_api", "src/fieldnotes_api.erl"}, {"sessions_tests", "test/fieldnotes_api_tests.erl"}]),
    checkpoint("browser preferences and JSON", App, Env, Version),
    commands(Root, "page_behavior_generate", App, Env),
    copy(Root, App, [{"page_behavior_page", "src/fieldnotes_interactive_show_page.erl"},
        {"page_behavior_template", "priv/views/interactive/show.mustache"},
        {"page_behavior_script", "priv/static/pages/interactive/show.js"},
        {"page_behavior_helper", "priv/static/pages/interactive/greeting.js"},
        {"page_behavior_style", "priv/static/pages/interactive/show.css"}]),
    copy(Root, App, [{"fieldnotes_assets", "priv/static/site.css"}]),
    prepare(Root, "assets", App, Env),
    fixture(Root, App, "onboarding_assets_tests.erl", "fieldnotes_assets_tests.erl"),
    checkpoint("styles and page behavior", App, Env, Version),
    run(["bin/zev", "build"], App, Env),
    browser(Root, App, Env),
    release(Root, App, Bundle, Work, Env),
    cors(Root, App, Env, Version),
    ct:pal("Passed: one cumulative Fieldnotes consumer, all chapter checkpoints, browser journeys, "
        "and a source-hidden relocated release with persistent records.").

%% The second chapter replaces the first note with an index in the same app.
folio(Root, Journey, Env, Version) ->
    Bootstrap = zev_tool_guide:sample(Root, "folio_bootstrap"),
    [~"zev new folio --minimal", ~"cd folio"] = binary:split(string:trim(Bootstrap), ~"\n", [global]),
    run(["sh", "-eu", "-c", binary_to_list(Bootstrap)], Journey, Env),
    App = filename:join(Journey, "folio"),
    copy(Root, App, [{"folio_first", "src/folio.erl"}, {"folio_home", "priv/views/home.mustache"},
        {"folio_first_tests", "test/folio_tests.erl"}]),
    run(["bin/zev", "build"], App, Env),
    run(["bin/zev", "test"], App, Env),
    pins(App, Version),
    copy(Root, App, [{"folio_notebook", "src/folio.erl"}, {"folio_index", "priv/views/home.mustache"},
        {"folio_layout", "priv/views/layouts/site.mustache"}, {"folio_note", "priv/views/note.mustache"},
        {"folio_css", "priv/static/site.css"}, {"folio_notebook_tests", "test/folio_tests.erl"}]),
    run(["bin/zev", "test"], App, Env),
    pins(App, Version),
    development_server(App, Env, "/", ~"Before the ferry", fun(_, _, Base) ->
        ct:pal("~ts", [zev_tool_browser:run(Root, "folio_test.ts", ["-A"], Root,
            [{"ZEV_TEST_BASE", Base} | Env], 90000)])
    end),
    commands(Root, "folio_sessions", App, Env),
    copy(Root, App, [{"folio_writing", "src/folio.erl"},
        {"folio_samples", "src/folio_samples.erl"},
        {"folio_memory", "src/folio_notes.erl"},
        {"folio_editor", "priv/views/editor.mustache"},
        {"folio_delete", "priv/views/delete.mustache"},
        {"folio_writing_index", "priv/views/home.mustache"},
        {"folio_read", "priv/views/note.mustache"},
        {"folio_writing_css", "priv/static/site.css"},
        {"folio_writing_tests", "test/folio_tests.erl"}]),
    run(["bin/zev", "build"], App, Env),
    run(["bin/zev", "test"], App, Env),
    pins(App, Version),
    folio_writing(Root, App, Env),
    commands(Root, "folio_data", App, Env),
    copy(Root, App, [{"folio_model", "src/folio_note.erl"},
        {"folio_store", "src/folio_notes.erl"},
        {"folio_storage_app", "src/folio.erl"},
        {"folio_storage_tests", "test/folio_tests.erl"}]),
    run(["bin/zev", "build"], App, Env),
    run(["bin/zev", "test"], App, Env),
    pins(App, Version),
    commands(Root, "folio_setup", App, Env),
    folio_writing(Root, App, Env),
    folio_restart(App, Env),
    Config = filename:join(App, "rebar.config"),
    Dependency = zev_tool_guide:sample(Root, "folio_dependency"),
    Original = zev_tool_files:read(Config),
    ok = file:write_file(Config, binary:replace(Original, ~"{deps, [",
        <<"{deps, [", Dependency/binary>>)),
    copy(Root, App, [{"folio_format", "src/folio_markdown.erl"},
        {"folio_preview_app", "src/folio.erl"},
        {"folio_preview", "priv/static/preview.js"},
        {"folio_preview_editor", "priv/views/editor.mustache"},
        {"folio_formatted", "priv/views/note.mustache"},
        {"folio_preview_css", "priv/static/site.css"},
        {"folio_preview_tests", "test/folio_tests.erl"},
        {"folio_preview_apps", "src/folio.app.src"}]),
    folio_build(App, Env, Version),
    folio_writing(Root, App, Env),
    folio_browser(Root, App, Env, "folio_preview_test.ts"),
    copy(Root, App, [{"folio_search_app", "src/folio.erl"},
        {"folio_search_note", "src/folio_note.erl"},
        {"folio_tag", "src/folio_tag.erl"},
        {"folio_search", "src/folio_search.erl"},
        {"folio_tagged_store", "src/folio_notes.erl"},
        {"folio_filters", "priv/views/home.mustache"},
        {"folio_tagged_editor", "priv/views/editor.mustache"},
        {"folio_tagged_read", "priv/views/note.mustache"},
        {"folio_search_css", "priv/static/site.css"},
        {"folio_search_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    commands(Root, "folio_migrate", App, Env),
    development_server(App, Env, "/", ~"A bookmark", fun(_, _, _) -> ok end),
    folio_writing(Root, App, Env),
    folio_browser(Root, App, Env, "folio_preview_test.ts"),
    folio_browser(Root, App, Env, "folio_search_test.ts"),
    copy(Root, App, [{"folio_idle_app", "src/folio.erl"},
        {"folio_idle_editor", "priv/views/editor.mustache"},
        {"folio_idle_css", "priv/static/site.css"},
        {"folio_idle_script", "priv/static/autosave.js"},
        {"folio_idle_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    folio_writing(Root, App, Env),
    folio_browser(Root, App, Env, "folio_autosave_test.ts"),
    Legacy = folio_create(App, Env, ~"A bookmark", #{
        ~"title" => ~"Old notebook", ~"body" => ~"Keep these words.", ~"tags" => ~"harbour"}),
    copy(Root, App, [{"folio_private_apps", "src/folio.app.src"},
        {"folio_private_password", "src/folio_password.erl"},
        {"folio_private_writer", "src/folio_writer.erl"},
        {"folio_private_command", "bin/writer"},
        {"folio_private_note", "src/folio_note.erl"},
        {"folio_private_store", "src/folio_notes.erl"},
        {"folio_private_search", "src/folio_search.erl"},
        {"folio_private_auth", "src/folio_auth.erl"},
        {"folio_private_app", "src/folio.erl"},
        {"folio_private_layout", "priv/views/layouts/site.mustache"},
        {"folio_private_login", "priv/views/login.mustache"},
        {"folio_private_delete", "priv/views/delete.mustache"},
        {"folio_private_css", "priv/static/site.css"},
        {"folio_private_idle", "priv/static/autosave.js"},
        {"folio_private_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    commands(Root, "folio_migrate", App, Env),
    Writers = string:trim(zev_tool_guide:sample(Root, "folio_private_create")),
    [folio_writer(App, Env, Line) || Line <- binary:split(Writers, ~"\n", [global])],
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        ct:pal("~ts", [zev_tool_browser:run(Root, "folio_private_test.ts", ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 90000)])
    end),
    Live = zev_tool_guide:sample(Root, "folio_live_dependency"),
    ok = zev_tool_files:replace(Config, ~"{deps, [", ["{deps, [", Live]),
    copy(Root, App, [{"folio_live_app", "src/folio.erl"},
        {"folio_live_apps", "src/folio.app.src"},
        {"folio_live_preview", "src/folio_preview.erl"},
        {"folio_live_editor", "priv/views/editor.mustache"},
        {"folio_live_script", "priv/static/preview.js"},
        {"folio_live_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 90000)])
         || Script <- ["folio_live_test.ts", "folio_private_test.ts"]]
    end),
    Channels = zev_tool_guide:sample(Root, "folio_share_dependency"),
    ok = zev_tool_files:replace(Config, ~"{deps, [", ["{deps, [", Channels]),
    copy(Root, App, [{"folio_share_app", "src/folio.erl"},
        {"folio_share_apps", "src/folio.app.src"},
        {"folio_share_access", "src/folio_access.erl"},
        {"folio_share_model", "src/folio_share.erl"},
        {"folio_share_store", "src/folio_notes.erl"},
        {"folio_share_room", "src/folio_room.erl"},
        {"folio_share_people", "src/folio_people.erl"},
        {"folio_share_view", "priv/views/sharing.mustache"},
        {"folio_share_layout", "priv/views/layouts/site.mustache"},
        {"folio_share_home", "priv/views/home.mustache"},
        {"folio_share_note", "priv/views/note.mustache"},
        {"folio_share_editor", "priv/views/editor.mustache"},
        {"folio_share_delete", "priv/views/delete.mustache"},
        {"folio_share_css", "priv/static/site.css"},
        {"folio_share_autosave", "priv/static/autosave.js"},
        {"folio_share_preview", "priv/static/preview.js"},
        {"folio_share_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    commands(Root, "folio_migrate", App, Env),
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 90000)])
         || Script <- ["folio_private_test.ts", "folio_live_test.ts", "folio_share_test.ts"]]
    end),
    copy(Root, App, [{"folio_together_app", "src/folio.erl"},
        {"folio_together_store", "src/folio_notes.erl"},
        {"folio_together_room", "src/folio_room.erl"},
        {"folio_together_people", "src/folio_people.erl"},
        {"folio_together_editor", "priv/views/editor.mustache"},
        {"folio_together_css", "priv/static/site.css"},
        {"folio_together_autosave", "priv/static/autosave.js"},
        {"folio_together_preview", "priv/static/preview.js"},
        {"folio_together_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 120000)])
         || Script <- ["folio_private_test.ts", "folio_live_test.ts", "folio_share_test.ts",
                       "folio_together_test.ts"]]
    end),
    copy(Root, App, [{"folio_files_app", "src/folio.erl"},
        {"folio_files_store", "src/folio_notes.erl"},
        {"folio_files_model", "src/folio_file.erl"},
        {"folio_files_part", "src/folio_part.erl"},
        {"folio_files_cleanup", "src/folio_cleanup.erl"},
        {"folio_files_editor", "priv/views/editor.mustache"},
        {"folio_files_note", "priv/views/note.mustache"},
        {"folio_files_delete", "priv/views/delete.mustache"},
        {"folio_files_css", "priv/static/site.css"},
        {"folio_files_autosave", "priv/static/autosave.js"},
        {"folio_files_script", "priv/static/files.js"},
        {"folio_files_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    commands(Root, "folio_migrate", App, Env),
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 120000)])
         || Script <- ["folio_private_test.ts", "folio_live_test.ts", "folio_share_test.ts",
                       "folio_together_test.ts", "folio_files_test.ts"]]
    end),
    copy(Root, App, [{"folio_recovery_model", "src/folio_history.erl"},
        {"folio_recovery_store", "src/folio_notes.erl"},
        {"folio_recovery_app", "src/folio.erl"},
        {"folio_recovery_note", "priv/views/note.mustache"},
        {"folio_recovery_history", "priv/views/history.mustache"},
        {"folio_recovery_delete", "priv/views/delete.mustache"},
        {"folio_recovery_layout", "priv/views/layouts/site.mustache"},
        {"folio_recovery_editor", "priv/views/editor.mustache"},
        {"folio_recovery_drafts", "priv/static/drafts.js"},
        {"folio_recovery_autosave", "priv/static/autosave.js"},
        {"folio_recovery_css", "priv/static/site.css"},
        {"folio_recovery_tests", "test/folio_tests.erl"}]),
    folio_build(App, Env, Version),
    commands(Root, "folio_migrate", App, Env),
    development_server(App, Env, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_UPGRADE", Legacy}, {"FOLIO_SHOTS", false} | Env], 120000)])
         || Script <- ["folio_private_test.ts", "folio_together_test.ts", "folio_files_test.ts",
                       "folio_recovery_test.ts"]]
    end),
    Pg = zev_tool_guide:sample(Root, "folio_ops_dependency"),
    ok = file:write_file(Config, binary:replace(zev_tool_files:read(Config), ~"{deps, [",
        <<"{deps, [", Pg/binary>>)),
    copy(Root, App, [{"folio_ops_database", "src/folio_database.erl"},
        {"folio_ops_apps", "src/folio.app.src"},
        {"folio_ops_store", "src/folio_notes.erl"},
        {"folio_ops_app", "src/folio.erl"},
        {"folio_ops_writer", "src/folio_writer.erl"},
        {"folio_ops_import", "bin/import_sqlite.py"},
        {"folio_ops_probe", "bin/read_probe.py"},
        {"folio_ops_tests", "test/folio_tests.erl"}]),
    Local = [{"FOLIO_DB", "sqlite"} | Env],
    folio_build(App, Local, Version),
    commands(Root, "folio_migrate", App, Local),
    development_server(App, Local, "/login", ~"Open notebook", fun(_, _, Base) ->
        [ct:pal("~ts", [zev_tool_browser:run(Root, "folio_database_test.ts", ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_CHECKPOINT", Step} | Local], 120000)])
         || Step <- ["prepare", "verify"]]
    end),
    copy(Root, App, [{"folio_deploy_app", "src/folio.erl"},
        {"folio_deploy_auth", "src/folio_auth.erl"},
        {"folio_deploy_release", "src/folio_release.erl"},
        {"folio_deploy_tests", "test/folio_release_tests.erl"},
        {"folio_deploy_start", "bin/render"},
        {"folio_deploy_image", "Dockerfile"},
        {"folio_deploy_ignore", ".dockerignore"},
        {"folio_deploy_blueprint", "render.yaml"}]),
    folio_build(App, Local, Version),
    commands(Root, "folio_deploy_build", App, Local),
    ct:pal("Passed Folio chapters 1 to 14 with the local database.").

folio_writer(App, Env, <<"sh bin/writer ", Name/binary>> = Line) ->
    Command = string:lexemes(binary_to_list(Line), " "),
    Process = zev_tool_process:start(Command, #{cwd => App, env => Env, pty => true}),
    try
        Password = <<"Only for testing å "/utf8, Name/binary>>,
        [begin
            zev_tool_process:output(Process, Prompt, 10000),
            ok = zev_tool_process:send(Process, <<Password/binary, "\n">>)
        end || Prompt <- [~"Password ", ~"Repeat password:"]],
        #{status := 0, output := Output} = zev_tool_process:until(Process,
            fun(#{status := S}) -> S =/= running end, 15000),
        nomatch = binary:match(Output, Password),
        contains(Output, <<"Created writer ", Name/binary>>)
    after zev_tool_process:stop(Process) end.

folio_build(App, Env, Version) ->
    run(["bin/zev", "build"], App, Env),
    run(["bin/zev", "test"], App, Env),
    {ok, Config} = file:consult(filename:join(App, "rebar.config")),
    Deps = proplists:get_value(deps, Config),
    {mork, "1.12.3"} = lists:keyfind(mork, 1, Deps),
    Requirement = "~> " ++ binary_to_list(Version),
    [Requirement] = lists:usort([V || {Name, V} <- Deps, Name =/= mork]),
    zev_tool_distribution:locked(App, Version).

folio_create(App, Env, Expected, Draft) ->
    development_server(App, Env, "/", Expected, fun(_, Client, Base) ->
        Form = zev_tool_http:get(Client, Base ++ "/new"),
        Fields = maps:merge(maps:from_list(zev_tool_html:fields(Form)), Draft),
        {ok, {{_, 303, _}, Headers, _}} = zev_tool_http:post_form(Client, Base ++ "/new",
            maps:to_list(Fields), [{"origin", Base}], []),
        "/notes/" ++ _ = proplists:get_value("location", Headers)
    end).

folio_restart(App, Env) ->
    Path = folio_create(App, Env, ~"Before the ferry", #{
        ~"title" => ~"A bookmark", ~"body" => ~"Read this after restarting."}),
    development_server(App, Env, "/", ~"A bookmark", fun(_, Client, Base) ->
        contains(zev_tool_http:get(Client, Base ++ Path), ~"Read this after restarting.")
    end).

folio_writing(Root, App, Env) ->
    folio_browser(Root, App, Env, "folio_write_test.ts").

folio_browser(Root, App, Env, Script) ->
    development_server(App, Env, "/", ~"New note", fun(_, _, Base) ->
        ct:pal("~ts", [zev_tool_browser:run(Root, Script, ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"FOLIO_SHOTS", false} | Env], 90000)])
    end).

bootstrap(Root, Journey, Env) ->
    %% Execute the displayed shell commands unchanged, selecting the separately
    %% packaged CLI through PATH. Keep the generated release-tag dependencies.
    Bootstrap = zev_tool_guide:sample(Root, "fieldnotes_bootstrap"),
    [~"zev new fieldnotes", ~"cd fieldnotes"] = binary:split(string:trim(Bootstrap), ~"\n", [global]),
    run(["sh", "-eu", "-c", binary_to_list(Bootstrap)], Journey, Env).

commands(Root, Name, App, Env) ->
    Lines = binary:split(string:trim(zev_tool_guide:sample(Root, Name)), <<"\n">>, [global]),
    [run(string:lexemes(binary_to_list(Line), " "), App, Env) || Line <- Lines, Line =/= <<>>], ok.

checkpoint(Name, App, Env, Version) ->
    %% Replacing a displayed app module can happen within one mtime second.
    run(["rebar3", "as", "test", "clean"], App, Env),
    run(["bin/zev", "test"], App, Env),
    pins(App, Version),
    ct:pal("Passed Fieldnotes checkpoint: ~ts.", [Name]).

pins(App, Version) ->
    {ok, Config} = file:consult(filename:join(App, "rebar.config")),
    Requirement = "~> " ++ binary_to_list(Version),
    [Requirement] = lists:usort([Declared || {_, Declared} <- proplists:get_value(deps, Config)]),
    zev_tool_distribution:locked(App, Version).

prepare(Root, Step, App, Env) -> run(["escript", filename:join(Root, "scripts/prepare_docs_tutorial"), Step, App], App, Env).
copy(Root, App, Files) -> zev_tool_guide:copy_samples(Root, App, Files).
fixture(Root, App, Name, Target) -> zev_tool_files:copy(filename:join(Root, "scripts/fixtures/" ++ Name),
    filename:join(App, "test/" ++ Target)).

browser(Root, App, Env) ->
    Cookie = development_server(App, Env, fun(_, Client, Base) ->
        {ok, {{_, 200, _}, Headers, Preferences}} = zev_tool_http:request(Client, get,
            {Base ++ "/preferences", []}, []),
        Fields = (maps:from_list(zev_tool_html:fields(Preferences)))#{~"name" => ~"Development memory name"},
        {ok, {{_, 303, _}, _, _}} = zev_tool_http:post_form(Client, Base ++ "/preferences", maps:to_list(Fields),
            [{"origin", Base}], []),
        ct:pal("~ts", [zev_tool_browser:run(Root, "learning_journey_test.ts", ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"ZEV_LEARNING_NATIVE", "0"} | Env], 180000)]),
        contains(zev_tool_http:get(Client, Base ++ "/preferences"), ~"Development memory name"),
        cookie_header(Headers)
    end),
    %% Change the model after the browser has saved books. Preview twice
    %% to prove planning leaves the file alone, then serve the same records.
    ok = zev_tool_files:replace(filename:join(App, "src/fieldnotes_book.erl"),
        ~"fields => #{", ~"fields => #{shelf => integer, "),
    Status = fun() -> run(["bin/zev", "db", "status", "--offline"], App, Env) end,
    contains(Status(), ~"{add,book,shelf}"),
    contains(Status(), ~"{add,book,shelf}"),
    run(["bin/zev", "db", "setup", "--offline"], App, Env),
    contains(Status(), ~"Schema is up to date."),
    development_server(App, Env, fun(_, Client, Base) ->
        contains(zev_tool_http:get(Client, Base ++ "/members"), ~"Saved"),
        contains(zev_tool_http:get(Client, Base ++ "/books"), ~"Second edition"),
        Preferences = replayed_preferences(Client, Base, Cookie),
        contains(Preferences, ~"value=\"\""),
        nomatch = binary:match(Preferences, ~"Development memory name")
    end),
    ct:pal("Passed: development restart retains both resources and clears memory preferences.").

%% Use the same interactive server for both reads. The browser is the only writer.
member_shell(Root, Server, Base, Env) ->
    Browser = fun(Phase) ->
        ct:pal("~ts", [zev_tool_browser:run(Root, "fieldnotes_shell_test.ts", ["-A"], Root,
            [{"ZEV_TEST_BASE", Base}, {"ZEV_MEMBER_PHASE", Phase} | Env], 90000)])
    end,
    Browser("create"),
    shell_example(Root, Server, "find", ~S'{ok, [#{name := ~"Nora Reed"}]}'),
    shell_example(Root, Server, "get", ~S'#{id := Id, active := true}'),
    shell_example(Root, Server, "count",
        ~S'{ok, [#{active := false, members := 1}, #{active := true, members := 1}]}'),
    shell_example(Root, Server, "trace", ~S'#{queries := 1, repeated := []}'),
    shell_example(Root, Server, "sql", ~S'<<"SELECT ", _/binary>>'),
    Browser("edit"),
    shell_example(Root, Server, "edit", "{true, false, true}"),
    ct:pal("Passed: Fieldnotes shell reads, grouped counts and a browser edit in one session.").

shell_example(Root, Server, Name, Expected) ->
    %% Run the displayed expressions as one block. A failure anywhere in
    %% the block must prevent the success line, even if a later read works.
    Source = zev_tool_guide:expression(Root, "fieldnotes_shell_" ++ Name),
    Code = binary:replace(Source, ~".\n", ~",\n", [global]),
    Marker = "FIELDNOTES_OK_" ++ Name,
    ok = zev_tool_process:send(Server, iolist_to_binary(
        [Expected, " = begin\n", Code, "\nend, io:format(\"~n", Marker, "~n\").\n"])),
    zev_tool_process:output(Server, ["[\r\n]", Marker, "\r?\n"], 15000).

development_server(App, Env, Check) ->
    development_server(App, Env, "/hello/Ada", ~"Hello, Ada.", Check).

development_server(App, Env, Path, Expected, Check) ->
    Port = zev_tool_http:free_port(), Base = "http://127.0.0.1:" ++ integer_to_list(Port),
    Server = zev_tool_process:start(["bin/zev", "server", "--port", integer_to_list(Port), "--no-reload"],
        #{cwd => App, env => [{"APP_ORIGIN", false} | Env], pty => true}),
    Client = zev_tool_http:open(zev_learning_journey),
    try
        zev_tool_guide:serving(Server, Client, Base, Path, Expected),
        Result = Check(Server, Client, Base),
        zev_tool_process:quit(Server),
        Result
    after zev_tool_process:stop(Server), zev_tool_http:close(Client) end.

cors(Root, App, Env, Version) ->
    Config = filename:join(App, "rebar.config"),
    Dependency = ["{zev_cors, \"~> ", Version, "\"},"],
    ok = zev_tool_files:replace(Config, ~"{deps, [", ["{deps, [\n", Dependency]),
    [Source, _] = binary:split(zev_tool_guide:sample(Root, "sessions_app"), ~"config() ->", [global]),
    [begin
        ModuleSource = binary:replace(Source, ~"-module(fieldnotes).", list_to_binary("-module(" ++ Module ++ ").")),
        ok = zev_tool_files:write(filename:join([App, "src", Module ++ ".erl"]),
            [ModuleSource, zev_tool_guide:sample(Root, Snippet)])
    end || {Module, Snippet} <- [{"fieldnotes_cors", "sessions_cors_config"}, {"fieldnotes_https", "https_deployment_01"}]],
    [begin
        ModuleSource = binary:replace(zev_tool_guide:sample(Root, Snippet),
            ~"-module(fieldnotes).", list_to_binary("-module(" ++ Module ++ ").")),
        ok = zev_tool_files:write(filename:join([App, "src", Module ++ ".erl"]), ModuleSource)
    end || {Module, Snippet} <- [{"fieldnotes_form_example", "form_app"},
        {"fieldnotes_session_example", "sessions_app"}]],
    run(["bin/zev", "build"], App, Env),
    Expression = ~S'{ok, _} = application:ensure_all_started(zev), [zev:compile(Module, #{port => 0}) || Module <- [fieldnotes_form_example, fieldnotes_session_example, fieldnotes_https]], App = zev:compile(fieldnotes_cors, #{port => 0}), Response = zev_web:handle(App, zev_web:request(options, <<"/api/preferences">>, #{headers => #{<<"origin">> => <<"https://frontend.example">>, <<"access-control-request-method">> => <<"POST">>, <<"access-control-request-headers">> => <<"content-type,x-csrf-token">>}})), 204 = maps:get(status, Response), <<"https://frontend.example">> = maps:get(<<"access-control-allow-origin">>, maps:get(headers, Response)), halt(0).',
    run(["erl", "-noshell", "-pa" | zev_tool_guide:paths(App)] ++ ["-eval", Expression], App, Env),
    pins(App, Version),
    ct:pal("Passed: displayed form/session/HTTPS/CORS configurations compile and preflight works without a session worker.").

release(Root, App, Bundle, Work, Env) ->
    ~B'export ZEV_DATABASE="$(cd ../fieldnotes-data && pwd)/fieldnotes.sqlite3"' =
        string:trim(zev_tool_guide:sample(Root, "fieldnotes_release_config")),
    [~"export APP_ORIGIN=http://127.0.0.1:4000", Setup, Status,
        ~"PORT=4000 _build/prod/rel/fieldnotes/bin/fieldnotes foreground"] = binary:split(string:trim(
            zev_tool_guide:sample(Root, "fieldnotes_release_start")), <<"\n">>, [global]),
    %% The control helper executes these same relx commands with bounded waits
    %% and verifies that the OS process belongs to this disposable release.
    [~"_build/prod/rel/fieldnotes/bin/fieldnotes rpc erlang node",
        ~"_build/prod/rel/fieldnotes/bin/fieldnotes rpc os getpid",
        ~"_build/prod/rel/fieldnotes/bin/fieldnotes stop"] = binary:split(string:trim(
            zev_tool_guide:sample(Root, "fieldnotes_release_stop")), <<"\n">>, [global]),
    commands(Root, "fieldnotes_release", App, Env),
    Release = filename:join(Work, "fieldnotes release"),
    ok = file:rename(filename:join(App, "_build/prod/rel/fieldnotes"), Release),
    Hidden = App ++ " hidden",
    ok = file:rename(App, Hidden),
    try
        Journey = filename:dirname(App),
        Data = filename:join(Journey, "fieldnotes-data"),
        Database = filename:join(Data, "fieldnotes.sqlite3"),
        [] = filelib:wildcard("lib/zev_data*", Release),
        [] = filelib:wildcard("lib/epgsql-*", Release),
        Launcher = filename:join(Release, "bin/fieldnotes"),
        Port = zev_tool_http:free_port(),
        Base = "http://127.0.0.1:" ++ integer_to_list(Port),
        ReleaseEnv = [Pair || {Name, _} = Pair <- zev_tool_release:environment(Env),
            not lists:member(Name, ["PORT", "ZEV_DATABASE", "APP_ORIGIN"])],
        Runtime = [{"PORT", integer_to_list(Port)}, {"ZEV_DATABASE", Database}, {"APP_ORIGIN", Base} |
            ReleaseEnv],
        %% Run the displayed offline commands against the moved artifact. The
        %% temporary paths and selected free port replace the reader's paths.
        Substitutions = #{"bin/zev" => filename:join(Bundle, "bin/zev"),
            "_build/prod/rel/fieldnotes/bin/fieldnotes" => Launcher},
        [run([maps:get(Word, Substitutions, Word) || Word <- string:lexemes(binary_to_list(Line), " ")],
            Work, Runtime) || Line <- [Setup, Status]],
        Cookie = release_server(Launcher, Work, Runtime, Base, fun(Client) ->
            {ok, {{_, 200, _}, Headers, Preferences}} = zev_tool_http:request(Client, get,
                {Base ++ "/preferences", []}, []),
            SavedCookie = cookie_header(Headers),
            contains(zev_tool_http:get(Client, Base ++ "/members"), ~"No records yet."),
            contains(zev_tool_http:get(Client, Base ++ "/books"), ~"No records yet."),
            ct:pal("~ts", [zev_tool_browser:run(Root, "learning_journey_test.ts", ["-A"], Root,
                [{"ZEV_TEST_BASE", Base}, {"ZEV_LEARNING_NATIVE", "0"} | Runtime], 180000)]),
            Body = zev_tool_http:get(Client, Base ++ "/books/new"),
            Values = (maps:from_list(zev_tool_html:fields(Body)))#{~"title" => ~"Release persisted book"},
            {ok, {{_, 303, _}, _, _}} = zev_tool_http:post_form(Client, Base ++ "/books", maps:to_list(Values),
                [{"origin", Base}], []),
            contains(zev_tool_http:get(Client, Base ++ "/books"), ~"Release persisted book"),
            PreferenceValues = (maps:from_list(zev_tool_html:fields(Preferences)))#{~"name" => ~"Ephemeral release name"},
            {ok, {{_, 303, _}, _, _}} = zev_tool_http:post_form(Client, Base ++ "/preferences",
                maps:to_list(PreferenceValues), [{"origin", Base}], []),
            contains(zev_tool_http:get(Client, Base ++ "/preferences"), ~"Ephemeral release name"),
            SavedCookie
        end),
        release_server(Launcher, Work, Runtime, Base, fun(Client) ->
            contains(zev_tool_http:get(Client, Base ++ "/books"), ~"Release persisted book"),
            contains(zev_tool_http:get(Client, Base ++ "/members"), ~"Saved"),
            contains(zev_tool_http:get(Client, Base ++ "/books"), ~"Second edition"),
            contains(zev_tool_http:get(Client, Base ++ "/teams/gardeners"), ~"Neighborhood gardeners"),
            contains(zev_tool_http:get(Client, Base ++ "/greeting"), ~"data-zev-live"),
            contains(zev_tool_http:get(Client, Base ++ "/interactive/released"), ~"interactive/show.js"),
            Preferences = replayed_preferences(Client, Base, Cookie),
            contains(Preferences, ~"value=\"\""),
            nomatch = binary:match(Preferences, ~"Ephemeral release name")
        end),
        false = filelib:is_dir(filename:join(Release, "data"))
    after ok = file:rename(Hidden, App) end.

release_server(Launcher, Work, Env, Base, Check) ->
    Server = zev_tool_process:start([Launcher, "foreground"], #{cwd => Work, env => Env}),
    Client = zev_tool_http:open(zev_learning_release),
    Probe = zev_tool_http:open(zev_learning_release_probe),
    try
        zev_tool_guide:serving(Server, Probe, Base, "/books/new", ~"Create"),
        ok = zev_tool_release:identity(Launcher, Work, Env, Server, "fieldnotes"),
        Result = Check(Client),
        ok = zev_tool_release:stop(Launcher, Work, Env, Server),
        Result
    after zev_tool_process:stop(Server), zev_tool_http:close(Probe), zev_tool_http:close(Client) end.

cookie_header(Headers) ->
    Cookies = [hd(string:split(Cookie, ";")) || {"set-cookie", Cookie} <- Headers],
    true = Cookies =/= [],
    lists:flatten(lists:join("; ", Cookies)).

replayed_preferences(Client, Base, Cookie) ->
    %% Send exactly the pre-restart cookie. A second selected cookie from
    %% httpc's fresh jar would correctly be rejected as malformed input.
    ok = httpc:set_options([{cookies, disabled}], Client),
    try
        {ok, {{_, 200, _}, _, Body}} = httpc:request(get,
            {Base ++ "/preferences", [{"cookie", Cookie}]}, [{timeout, 5000}], [{body_format, binary}], Client),
        Body
    after ok = httpc:set_options([{cookies, enabled}], Client) end.

contains(Bytes, Text) -> true = binary:match(Bytes, Text) =/= nomatch, ok.
run(Args, App, Env) -> zev_tool_distribution:run(Args, App, Env, 180000).
