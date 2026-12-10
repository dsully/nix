{
  lib,
  pkgs,
  keystone,
  address,
  controller,
}: let
  postgres = pkgs.postgresql_18.withPackages (ps: [ps.pgvector]);
  dbUser = "keystone-db";
  state = "/var/lib/${dbUser}";
  socket = "/run/${dbUser}";

  hba = pkgs.writeText "keystone-pg_hba.conf" ''
    local   all             ${dbUser}      peer
    local   postgres        keystone      peer
    hostssl unifi-protect   unifi-protect  ${controller}/32  scram-sha-256
  '';

  config = pkgs.writeText "keystone-postgresql.conf" ''
    listen_addresses = '${address}'
    unix_socket_directories = '${socket}'
    hba_file = '${hba}'
    ssl = on
    ssl_min_protocol_version = 'TLSv1.2'
    ssl_cert_file = '${state}/server.crt'
    ssl_key_file = '${state}/server.key'
    password_encryption = 'scram-sha-256'
  '';

  prepare = pkgs.writeShellApplication {
    name = "keystone-db-prepare";
    runtimeInputs = [postgres pkgs.openssl];
    text = ''
      umask 077

      if [[ ! -s data/PG_VERSION ]]; then
        initdb -D data --no-locale --encoding=UTF8 --auth-local=peer --auth-host=reject
      fi

      if [[ ! -s '${state}/server.key' || ! -s '${state}/server.crt' ]]; then
        openssl req -new -x509 -newkey rsa:2048 -noenc -days 3650 \
          -subj '/CN=keystone' -addext 'subjectAltName=IP:${address}' \
          -keyout '${state}/server.key.new' -out '${state}/server.crt.new'

        mv '${state}/server.key.new' '${state}/server.key'
        mv '${state}/server.crt.new' '${state}/server.crt'
      fi
    '';
  };

  initialize = pkgs.writeShellApplication {
    name = "keystone-db-initialize";
    runtimeInputs = [postgres];
    text = ''
      until pg_isready --quiet --host='${socket}' --dbname=postgres; do sleep 1; done

      exec psql --no-psqlrc --set=ON_ERROR_STOP=1 --host='${socket}' --dbname=postgres \
        --file='${keystone.src}/docker/init-protect-db.sql'
    '';
  };
in {
  enable = true;
  description = "Keystone Find Anything database";
  requires = ["keystone-network.service"];
  after = ["keystone-network.service"];
  serviceConfig = {
    User = dbUser;
    Group = dbUser;
    StateDirectory = dbUser;
    StateDirectoryMode = "0700";
    RuntimeDirectory = dbUser;
    WorkingDirectory = state;
    ExecStartPre = lib.getExe prepare;
    ExecStart = "${postgres}/bin/postgres -D ${state}/data -c config_file=${config}";
    ExecStartPost = lib.getExe initialize;
    TimeoutStartSec = "60s";
    KillSignal = "SIGINT";
    Restart = "on-failure";
    NoNewPrivileges = true;
  };
}
