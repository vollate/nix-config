{ config, pkgs, ... }:
let
  job = builtins.toJSON config.nixosVollate.monitoring.jobNames.node;
  hits = "rate(node_bcache_cache_hits_total{job=${job}}[1m])";
  misses = "rate(node_bcache_cache_misses_total{job=${job}}[1m])";
  datasource = {
    type = "prometheus";
    uid = "prometheus";
  };
  target = refId: legendFormat: expr: {
    inherit
      refId
      legendFormat
      expr
      datasource
      ;
    interval = "1m";
    range = true;
  };
  panel = id: title: description: unit: targets: {
    inherit
      id
      title
      description
      targets
      datasource
      ;
    type = "timeseries";
    gridPos = {
      x = (id - 1) * 8;
      y = 0;
      w = 8;
      h = 10;
    };
    fieldConfig.defaults = {
      inherit unit;
      min = 0;
    }
    // (if unit == "percent" then { max = 100; } else { });
    options.legend = {
      displayMode = "table";
      placement = "bottom";
      calcs = [ "lastNotNull" ];
    };
  };
  dashboard = {
    uid = "msi-bcache";
    title = "MSI · bcache";
    schemaVersion = 39;
    refresh = "1m";
    time = {
      from = "now-6h";
      to = "now";
    };
    panels = [
      (panel 1 "Dirty cache" "尚未写回 HDD 的数据量及内核动态回写目标。" "bytes" [
        (target "A" "Dirty · {{backing_device}}" "node_bcache_dirty_data_bytes{job=${job}}")
        (target "B" "Target · {{backing_device}}" "node_bcache_dirty_target_bytes{job=${job}}")
      ])
      (panel 2 "Read cache occupancy" "内核 priority_stats 的 Clean 桶占比，不含脏数据、元数据及空闲桶。" "percent" [
        (target "A" "Clean · {{cache_device}}" "node_bcache_priority_stats_clean_percent{job=${job}}")
      ])
      (panel 3 "Read cache hit ratio" "最近 1 分钟按读请求计算，不含 bypass；没有可统计的读取时留空。" "percent" [
        (target "A" "Hit ratio · {{backing_device}}" "100 * ${hits} / ((${hits} + ${misses}) > 0)")
      ])
    ];
  };
in
{
  services.grafana.provision.dashboards.settings.providers = [
    {
      name = "msi-bcache";
      type = "file";
      options.path = pkgs.writeTextDir "bcache.json" (builtins.toJSON dashboard);
    }
  ];

  # node_exporter's priorityStats exposes unused and metadata, but not Clean.
  services.prometheus.exporters.node.extraFlags = [
    "--collector.textfile.directory=/run/bcache-metrics"
  ];
  systemd.timers.bcache-metrics = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "30s";
      OnCalendar = "minutely";
      AccuracySec = "1s";
    };
  };
  systemd.services.bcache-metrics = {
    description = "Collect bcache clean bucket occupancy for node_exporter";
    serviceConfig = {
      Type = "oneshot";
      User = "node-exporter";
      RuntimeDirectory = "bcache-metrics";
      RuntimeDirectoryPreserve = "yes";
    };
    script = ''
      out="$RUNTIME_DIRECTORY/bcache.prom"
      trap 'rm -f "$out.tmp" "$out"' ERR
      echo '# TYPE node_bcache_priority_stats_clean_percent gauge' > "$out.tmp"
      for stats in /sys/fs/bcache/*/cache[0-9]*/priority_stats; do
        [ -e "$stats" ] || continue
        ${pkgs.gawk}/bin/awk -F '[[:space:]]+' '
          $1 == "Clean:" && $2 ~ /^[0-9]+%$/ {
            split(FILENAME, path, "/")
            printf "node_bcache_priority_stats_clean_percent{uuid=\"%s\",cache_device=\"%s\"} %d\n", path[5], path[6], $2
            found = 1
          }
          END { if (!found) exit 1 }
        ' "$stats" >> "$out.tmp"
      done
      mv "$out.tmp" "$out"
    '';
  };
}
