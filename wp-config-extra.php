<?php
// Additional WordPress configuration for Azure Container Apps

// Redis configuration for object caching
if (defined('WP_REDIS_HOST') && defined('WP_REDIS_PORT')) {
    define('WP_REDIS_HOST', getenv('WP_REDIS_HOST') ?: 'redis');
    define('WP_REDIS_PORT', getenv('WP_REDIS_PORT') ?: 6379);
    define('WP_REDIS_PASSWORD', getenv('WP_REDIS_PASSWORD') ?: '');
    define('WP_REDIS_DATABASE', 0);
    define('WP_REDIS_TIMEOUT', 1);
    define('WP_REDIS_READ_TIMEOUT', 1);
    define('WP_REDIS_DATABASE', 0);
    define('WP_REDIS_GLOBAL_GROUPS', array('blog-details', 'blog-id-cache', 'blog-lookup', 'global-posts', 'networks', 'rss', 'sites', 'site-details', 'site-lookup', 'site-options', 'site-transient', 'users', 'useremail', 'userlogins', 'usermeta', 'user_meta', 'userslugs'));
    define('WP_REDIS_IGNORE_GROUPS', array('counts', 'plugins'));
    define('WP_REDIS_GLOBAL_GROUPS', array('blog-details', 'blog-id-cache', 'blog-lookup', 'global-posts', 'networks', 'rss', 'sites', 'site-details', 'site-lookup', 'site-options', 'site-transient', 'users', 'useremail', 'userlogins', 'usermeta', 'user_meta', 'userslugs'));
    define('WP_REDIS_IGNORE_GROUPS', array('counts', 'plugins'));
}

// Azure Storage configuration for media files
if (defined('AZURE_STORAGE_CONNECTION_STRING')) {
    define('AZURE_STORAGE_CONNECTION_STRING', getenv('AZURE_STORAGE_CONNECTION_STRING'));
}

// Security enhancements
define('DISALLOW_FILE_EDIT', true);
define('DISALLOW_FILE_MODS', false); // Allow plugin/theme updates via wp-cli
define('AUTOMATIC_UPDATER_DISABLED', true); // Disable automatic updates (we handle via wp-cli)
define('WP_AUTO_UPDATE_CORE', false); // Disable automatic core updates

// Performance optimizations
define('WP_CACHE', true);
define('COMPRESS_CSS', true);
define('COMPRESS_SCRIPTS', true);
define('ENFORCE_GZIP', true);

// Memory and execution time limits
ini_set('memory_limit', '256M');
ini_set('max_execution_time', 300);

// Logging
define('WP_DEBUG', false);
define('WP_DEBUG_LOG', false);
define('WP_DEBUG_DISPLAY', false);

// SSL configuration
if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) && $_SERVER['HTTP_X_FORWARDED_PROTO'] === 'https') {
    $_SERVER['HTTPS'] = 'on';
    define('FORCE_SSL_ADMIN', true);
}

// Azure Container Apps specific configurations
define('WP_HOME', 'https://' . $_SERVER['HTTP_HOST']);
define('WP_SITEURL', 'https://' . $_SERVER['HTTP_HOST']);

// Disable file editing in admin
define('DISALLOW_FILE_EDIT', true);

// Set proper file permissions
define('FS_METHOD', 'direct');
