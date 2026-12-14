{ pkgs, lib }:
let
  activateAgentConfig = lib.agents.mkActivateAgentConfiguration pkgs { };
  configMerge = lib.agents.mkConfigMerge pkgs;
  schema = ../lib/agents/agent-config.schema.json;
in
{
  codebox-init =
    pkgs.runCommand "codebox-init-test"
      {
        nativeBuildInputs = [
          activateAgentConfig
          configMerge
          pkgs.check-jsonschema
          pkgs.jq
          pkgs.yq-go
        ];
      }
      ''
        export HOME=$TMPDIR/home
        export CODEBOX_INIT_DIR=$TMPDIR/init
        mkdir -p $HOME $CODEBOX_INIT_DIR $TMPDIR/skill-a $TMPDIR/skill-b $TMPDIR/memory

        echo memory > $TMPDIR/memory/AGENTS.md

        cat > $CODEBOX_INIT_DIR/00-base.yaml <<YAML
        apiVersion: bikeshed.szakallas.net/v1alpha1
        kind: AgentConfig
        metadata:
          name: base
        spec:
          skills:
            enable: true
            directory: .agents/skills
            entries:
              skill-a: { source: $TMPDIR/skill-a }
          harnesses:
            opencode:
              enable: true
              userDirectory: .config/opencode
              linkSkills: true
              skillsDirectory: .config/opencode/skills
              memory:
                enable: true
                directory: .config/opencode
                target: AGENTS.md
                source: $TMPDIR/memory/AGENTS.md
              mcp:
                strategy: merge
                target: .config/opencode/opencode.json
                servers:
                  mcp:
                    one: { type: remote, url: "https://one.example" }
              settings:
                target: .config/opencode/opencode.json
                entries:
                  provider.acme:
                    value: { options: { baseURL: "https://llm.example/v1" } }
            codex:
              enable: false
              mcp:
                target: .codex/config.toml
                servers:
                  mcp_servers:
                    nope: { url: "https://nope.example" }
            vibe:
              enable: true
              userDirectory: .vibe
              mcp:
                strategy: merge
                target: .vibe/config.toml
                format: toml
                mergeKey: .mcp_servers[].name
                servers:
                  mcp_servers:
                    - { name: one, transport: http, url: "https://one.example" }
        YAML

        cat > $CODEBOX_INIT_DIR/10-user.yaml <<YAML
        apiVersion: bikeshed.szakallas.net/v1alpha1
        kind: AgentConfig
        metadata:
          name: user-override
        spec:
          skills:
            entries:
              skill-b: { source: $TMPDIR/skill-b }
          harnesses:
            opencode:
              mcp:
                servers:
                  mcp:
                    two: { type: remote, url: "https://two.example" }
              settings:
                entries:
                  provider.acme:
                    value: { options: { apiKey: secret }, npm: acme-sdk }
                  theme:
                    value: light
                    strategy: replace
            claude-qwen:
              enable: true
              harness: claude
              userDirectory: .claude-qwen
              linkSkills: true
              skillsDirectory: .claude-qwen/skills
              wrapper:
                sessionVariables:
                  CLAUDE_CONFIG_DIR: \$HOME/.claude-qwen
        YAML

        # Validate documents against the JSON Schema
        check-jsonschema --schemafile ${schema} $CODEBOX_INIT_DIR/00-base.yaml
        check-jsonschema --schemafile ${schema} $CODEBOX_INIT_DIR/10-user.yaml

        # pre-existing config written by the harness, and a stale link
        mkdir -p $HOME/.config/opencode/skills $HOME/.vibe
        echo '{"mcp":{"cli":{"type":"local"}},"theme":"dark"}' > $HOME/.config/opencode/opencode.json
        printf 'active_model = "devstral"\n\n[[mcp_servers]]\nname = "cli"\ntransport = "stdio"\ncommand = "cli-mcp"\n\n[[mcp_servers]]\nname = "one"\ntransport = "http"\nurl = "https://stale.example"\n' > $HOME/.vibe/config.toml
        ln -s /nonexistent $HOME/.config/opencode/skills/stale

        # Both command names should work identically
        activate-agent-configuration
        codebox-init

        test -L $HOME/.agents/skills/skill-a
        test -L $HOME/.agents/skills/skill-b
        test -L $HOME/.config/opencode/skills/skill-b
        test -L $HOME/.claude-qwen/skills/skill-a
        test ! -e $HOME/.config/opencode/skills/stale
        test -L $HOME/.config/opencode/AGENTS.md
        test ! -e $HOME/.codex

        # Wrapper scripts
        test -x $HOME/.bikeshed/bin/opencode
        test -x $HOME/.bikeshed/bin/claude-qwen
        grep -q 'export CLAUDE_CONFIG_DIR="\$HOME/\.claude-qwen"' $HOME/.bikeshed/bin/claude-qwen

        jq -e '.theme == "light" and (.mcp | keys == ["cli","one","two"])
          and .provider.acme == {options: {baseURL: "https://llm.example/v1", apiKey: "secret"}, npm: "acme-sdk"}' \
          $HOME/.config/opencode/opencode.json

        yq -p toml -o json '.' $HOME/.vibe/config.toml | jq -e '.active_model == "devstral"
          and (.mcp_servers | length == 2)
          and (.mcp_servers | map(.name) == ["cli", "one"])
          and (.mcp_servers[] | select(.name == "one") | .url == "https://one.example")'

        # TOML target
        mkdir -p $TMPDIR/t
        printf '[mcp_servers.old]\nurl = "https://old.example"\n' > $TMPDIR/t/config.toml
        echo '[{"path":["mcp_servers","new"],"value":{"url":"https://new.example"},"strategy":"replace"}]' > $TMPDIR/t/ops.json
        bikeshed-config-merge $TMPDIR/t/config.toml $TMPDIR/t/ops.json
        yq -p toml -o json -e '.mcp_servers.old != null and .mcp_servers.new != null' $TMPDIR/t/config.toml

        # mergeKey with arbitrary property name and explicit format
        printf '{"nested":{"items":[{"id":"keep","v":1},{"id":"upd","v":1}]}}' > $TMPDIR/t/custom.conf
        echo '[{"mergeKey":".nested.items[].id","strategy":"merge","value":{"nested":{"items":[{"id":"upd","v":2},{"id":"add","v":3}]}}}]' > $TMPDIR/t/custom-ops.json
        bikeshed-config-merge $TMPDIR/t/custom.conf $TMPDIR/t/custom-ops.json json
        jq -e '.nested.items == [{"id":"keep","v":1},{"id":"upd","v":2},{"id":"add","v":3}]' $TMPDIR/t/custom.conf

        # Test running with explicit base_spec and overrides_dir arguments
        export HOME=$TMPDIR/home2
        mkdir -p $HOME $TMPDIR/overrides
        cat > $TMPDIR/overrides/extra.yaml <<YAML
        apiVersion: bikeshed.szakallas.net/v1alpha1
        kind: AgentConfig
        metadata:
          name: extra
        spec:
          harnesses:
            opencode:
              enable: true
        YAML
        activate-agent-configuration "$CODEBOX_INIT_DIR/00-base.yaml" "$TMPDIR/overrides"
        test -x $HOME/.bikeshed/bin/opencode
        test -L $HOME/.agents/skills/skill-a

        # Legacy CodeboxInit kind is also accepted for backwards compatibility
        cat > $TMPDIR/overrides/legacy.yaml <<YAML
        apiVersion: bikeshed.szakallas.net/v1alpha1
        kind: CodeboxInit
        metadata:
          name: legacy
        spec:
          harnesses:
            opencode:
              enable: true
        YAML
        activate-agent-configuration "$CODEBOX_INIT_DIR/00-base.yaml" "$TMPDIR/overrides/legacy.yaml"

        # wrong apiVersion is rejected
        sed -i 's#v1alpha1#v0#' $CODEBOX_INIT_DIR/10-user.yaml
        if activate-agent-configuration; then echo "expected failure" >&2; exit 1; fi

        touch $out
      '';
}
