#!/bin/bash

# WordPress Update Script for Container Apps
# This script updates WordPress core, plugins, and themes using wp-cli

set -e

# Set WordPress path
WP_PATH="/var/www/html"

# Log function
log() {
    echo "[$(date '+%Y-%m-%s %H:%M:%S')] $1" | tee -a /var/log/wordpress-updates.log
}

log "Starting WordPress update process..."

# Change to WordPress directory
cd "$WP_PATH"

# Update WordPress core
log "Updating WordPress core..."
wp core update --allow-root --path="$WP_PATH"

# Update all plugins
log "Updating plugins..."
wp plugin update --all --allow-root --path="$WP_PATH"

# Update all themes
log "Updating themes..."
wp theme update --all --allow-root --path="$WP_PATH"

# Update WordPress core database if needed
log "Updating WordPress database..."
wp core update-db --allow-root --path="$WP_PATH"

# Clear any caches
log "Clearing caches..."
wp cache flush --allow-root --path="$WP_PATH" 2>/dev/null || true

# Optimize database
log "Optimizing database..."
wp db optimize --allow-root --path="$WP_PATH"

# Set proper permissions
log "Setting permissions..."
chown -R www-data:www-data /var/www/html/wp-content/
chmod -R 755 /var/www/html/wp-content/

log "WordPress update process completed successfully!"

# Optional: Restart Apache to ensure all changes are loaded
# This is handled by the container restart in the GitHub Actions workflow
