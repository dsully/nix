{
  mkUserModule,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.home) homeDirectory;
  inherit (config.system) hostName;

  withRemoteForwards = block:
    block
    // {
      RemoteForward = map (port: {
        bind = {inherit port;};
        host = {
          address = "localhost";
          inherit port;
        };
      }) (lib.range 2224 2226);
    };

  # Tailscale CLI lives in different places depending on how it was installed.
  # On jarvis it's the `tailscale-app` cask; on the Linux server it's a daemon
  # package. Either way an absolute path is needed because `Match exec` runs
  # via /bin/sh with a stripped environment.
  tailscaleBin =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
    else "${pkgs.tailscale}/bin/tailscale";

  # Exits 0 if tailscaled is up AND the named peer is currently online.
  # Matches on DNSName prefix (e.g. "gateway") rather than the peer's OS
  # HostName, because the two don't always coincide -- the UDM advertises
  # itself as "udm-pro" but its tailnet DNS name is "gateway.<tailnet>".
  tsPeerOnline = pkgs.writeShellScript "ssh-ts-peer-online" ''
    ${tailscaleBin} status --json 2>/dev/null \
      | ${lib.getExe pkgs.jq} -e --arg h "$1" \
          'any(.Peer[]?; (.DNSName | startswith($h + ".")) and .Online == true)' \
          >/dev/null 2>&1
  '';

  # The single LAN whose direct addresses are preferable to the tailscale
  # overlay: the home network. Any peer whose `lan` field starts with this
  # prefix gets an "am I sitting on it right now?" guard wrapped around the
  # tailscale override. A different 10.x or 192.168.x network elsewhere will
  # not match, so the override still fires when away from home.
  homeLanPrefix = "10.0.0.";

  # Exits 0 if this host currently has an IPv4 address on the home LAN.
  # `ifconfig` (darwin) and `ip addr` (linux) both emit the literal
  # substring "inet <addr>", so a single grep handles both.
  ifaceCmd =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "/sbin/ifconfig"
    else "${pkgs.iproute2}/bin/ip addr";
  # Other networks also use 10.0.0.0/24, so confirm the UniFi console answers with a home-only record.
  onHomeLan = pkgs.writeShellScript "ssh-on-home-lan" ''
    ${ifaceCmd} 2>/dev/null | grep -q "inet ${homeLanPrefix}" &&
      [ "$(${pkgs.dnsutils}/bin/dig +short +time=1 +tries=1 @${homeLanPrefix}1 server.sully.org A 2>/dev/null)" = "${homeLanPrefix}100" ]
  '';

  # Match-exec body: peer online AND (when the peer is itself a home-LAN host)
  # I'm not currently on that LAN.
  tsExec = name: lanIp:
    if lib.hasPrefix homeLanPrefix lanIp
    then ''! ${onHomeLan} && ${tsPeerOnline} ${name}''
    else "${tsPeerOnline} ${name}";

  # ControlMaster=no only prevents *creating* a master; ssh will still reuse an
  # existing socket at ControlPath. Since SetEnv/SendEnv are applied once at
  # master setup, a stale master makes these hosts serve empty SSH_CLIENT_*.
  # ControlPath=none is the only setting that guarantees a fresh connection.
  muxOff = {
    ControlMaster = "no";
    ControlPersist = "no";
    ControlPath = "none";
  };

  # Hosts with a non-tailscale address (LAN or public). Those with `ts` are
  # also reachable via MagicDNS: a sibling Match block overrides HostName to
  # the ts.net name when tailscaled is up. zap has no `ts`, so it always uses
  # its public address and OpenSSH rather than Tailscale SSH.
  # Trailing dots stop a MagicDNS miss from falling through to the *.sully.org wildcard (zap).
  dual = {
    zap = {
      ip = "172.104.194.233";
      forward = true;
      mux = true;
      aliases = ["er"];
    };
    ca = {
      ip = "192.46.222.69";
      ts = "ca.tail2ca1.ts.net.";
      forward = false;
      mux = false;
    };
    tnt = {
      ip = "172.236.14.101";
      ts = "tnt.tail2ca1.ts.net.";
      forward = false;
      mux = false;
    };
    server = {
      ip = "10.0.0.100";
      ts = "server.tail2ca1.ts.net.";
      forward = true;
      mux = true;
    };
  };

  mkHost = _: s: let
    base = {HostName = s.ip;} // lib.optionalAttrs (!s.mux) muxOff;
  in
    if s.forward
    then withRemoteForwards base
    else base;

  # Key each Host block on its primary name plus any aliases ("Host zap er")
  # so an alias inherits the same HostName, forwards, and mux settings.
  mkHostBlocks =
    lib.mapAttrs' (n: s:
      lib.nameValuePair (lib.concatStringsSep " " ([n] ++ (s.aliases or []))) (mkHost n s));

  mkTsMatch = name: s: {
    header = ''Match originalhost ${lib.concatStringsSep "," ([name] ++ (s.aliases or []))} exec "${tsExec name s.ip}"'';
    HostName = s.ts;
  };

  # Attr-key prefix `0-` ensures these emit before any Host block in the
  # generated ~/.ssh/config (home-manager sorts blocks alphabetically by attr
  # key). Required because ssh_config uses first-value-wins per option, so a
  # Match override must appear before its corresponding Host block.
  tsMatches = lib.mapAttrs' (n: s: lib.nameValuePair "0-ts-${n}" (mkTsMatch n s)) (lib.filterAttrs (_: s: s ? ts) dual);
in
  mkUserModule {
    name = "ssh";

    parts.opnixKey = {
      default = false;
      home.programs.onepassword-secrets.secrets.sshPrivateKey = {
        reference = "op://Services/${hostName}/private key";
        path = ".ssh/id_ed25519";
      };
    };

    home = {
      # The `Host *` block below sets ControlPath under ~/.ssh/sockets, but
      # home-manager never creates that directory. Any ssh invocation inheriting
      # `Host *` (e.g. iOS Toolbox's ssh_to_device.expect connecting to
      # root@localhost) then dies with "unix_listener: cannot bind ... No such
      # file or directory". Create it here so multiplexing works everywhere.
      home.activation.sshSockets = lib.hm.dag.entryAfter ["writeBoundary"] ''
        run mkdir -p "${homeDirectory}/.ssh/sockets"
        run chmod 700 "${homeDirectory}/.ssh/sockets"
      '';

      programs.ssh = {
        enable = true;

        enableDefaultConfig = false;

        settings = lib.mkMerge [
          ({
              "*" = {
                AddKeysToAgent = "yes";
                Compression = true;
                ControlMaster = "auto";
                ControlPath = "~/.ssh/sockets/%r@%h-%p";
                ControlPersist = "10m";
                # 1Password's agent gates each signature behind Touch ID, so remote sudo via pam_ssh_agent_auth prompts here.
                ForwardAgent = lib.mkDefault (
                  if pkgs.stdenv.hostPlatform.isDarwin
                  then ''"~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"''
                  else true
                );
                ServerAliveInterval = 10;
                IdentityAgent = "SSH_AUTH_SOCK";
                UseKeychain = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin "yes";
                SendEnv = "COLORTERM TERM_PROGRAM TERM_PROGRAM_VERSION";
                SetEnv = {
                  SSH_CLIENT_HOME = homeDirectory;
                  SSH_CLIENT_MOUNT = "/Volumes";
                  SSH_CLIENT_OS = "Darwin";
                };
              };

              "github.com" = {
                User = "git";
                HostName = "github.com";
                IdentitiesOnly = true;
                ControlMaster = "no";
                ControlPersist = "no";
              };
            }
            // (mkHostBlocks dual)
            // tsMatches)

          (lib.mkIf (hostName != "friday") {
            "sisyphus" = {
              HostName = "10.0.0.135";
              User = "pi";
            };

            "unifi gateway 10.0.0.1" = {
              HostName = "10.0.0.1";
              User = "root";
              IdentityFile = "${homeDirectory}/.ssh/id_rsa";
              LocalForward = [
                {
                  bind.port = 27017;
                  host.address = "127.0.0.1";
                  host.port = 27117;
                }
              ];
            };

            "0-ts-gateway" = {
              header = ''Match originalhost gateway exec "${tsExec "gateway" "10.0.0.1"}"'';
              HostName = "gateway.tail2ca1.ts.net.";
            };

            "nvr" = {
              User = "root";
              HostName = "10.0.0.2";
              IdentityFile = "${homeDirectory}/.ssh/id_rsa";
            };

            "switch" = {
              HostName = "10.0.0.3";
              User = "ubnt";
              IdentityFile = "${homeDirectory}/.ssh/id_rsa";
            };
          })

          (lib.mkIf (hostName != "jarvis") {
            "jarvis" = {
              HostName = "10.0.0.98";
            };

            "0-ts-jarvis" = {
              header = ''Match originalhost jarvis exec "${tsExec "jarvis" "10.0.0.98"}"'';
              HostName = "jarvis.tail2ca1.ts.net.";
            };
          })

          (lib.mkIf (hostName == "jarvis") {
            # known_hosts here has the key under this name, not under the one with the trailing dot.
            "0-ts-server".HostKeyAlias = "server";

            "travel" = {
              HostName = "192.168.8.1";
              User = "root";
            };

            "work" = {
              HostName = "10.0.0.95";
            };
          })
        ];
      };
    };
  }
