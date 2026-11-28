#!/bin/bash
set -e

if [ -z "$RFP_DOMAIN_NAME" ]; then
    echo "ERROR: RFP_DOMAIN_NAME is not set" >&2
    exit 1
fi

SITE_CONFIG="/home/frappe/frappe-bench/sites/${RFP_DOMAIN_NAME}/site_config.json"

if [ ! -f "$SITE_CONFIG" ]; then
    echo "-> Site config not found, running setup"
    /home/frappe/frappe-bench/railway-setup.sh
fi

# Complete the release migration before starting workers or serving requests.
site_dir="/home/frappe/frappe-bench/sites/${RFP_DOMAIN_NAME}"
migration_marker="${site_dir}/private/.migrated-frappe-16.61.0-erpnext-16.61.0"
if [ ! -f "$migration_marker" ]; then
    echo "-> Backing up and migrating site to 16.61.0"
    runuser -u frappe -- bench --site "$RFP_DOMAIN_NAME" backup --with-files
    runuser -u frappe -- bench --site "$RFP_DOMAIN_NAME" migrate
    runuser -u frappe -- touch "$migration_marker"
fi

echo "-> Clearing cache"
su frappe -c "bench execute frappe.cache_manager.clear_global_cache"

echo "-> Resolving paths"
BENCH_PATH=$(su frappe -c "which bench")
NODE_PATH=$(su frappe -c "which node")
export BENCH_PATH NODE_PATH

echo "-> Bursting env into config"
envsubst '$RFP_DOMAIN_NAME' < /home/frappe/temp_nginx.conf > /etc/nginx/conf.d/default.conf
envsubst '$BENCH_PATH,$NODE_PATH' < /home/frappe/temp_supervisor.conf > /home/frappe/supervisor.conf

echo "-> Starting nginx"
nginx

echo "-> Starting supervisor"
/usr/bin/supervisord -c /home/frappe/supervisor.conf
