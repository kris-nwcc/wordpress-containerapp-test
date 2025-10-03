# WordPress with wp-cli for automated updates
FROM wordpress:6.4-php8.2-apache

# Install wp-cli
RUN curl -O https://raw.githubusercontent.com/wp-cli/wp-cli/gh-pages/phar/wp-cli.phar \
    && chmod +x wp-cli.phar \
    && mv wp-cli.phar /usr/local/bin/wp

# Install additional PHP extensions and tools
RUN apt-get update && apt-get install -y \
    git \
    unzip \
    wget \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Install Redis PHP extension for caching
RUN pecl install redis && docker-php-ext-enable redis

# Install additional WordPress CLI packages
RUN wp --allow-root --path=/var/www/html core install-deps --version=latest

# Copy custom configuration files
COPY wp-config-extra.php /usr/local/etc/php/conf.d/
COPY custom-php.ini /usr/local/etc/php/conf.d/

# Create directory for uploads
RUN mkdir -p /var/www/html/wp-content/uploads \
    && chown -R www-data:www-data /var/www/html/wp-content/uploads

# Copy update script
COPY update-wordpress.sh /usr/local/bin/update-wordpress.sh
RUN chmod +x /usr/local/bin/update-wordpress.sh

# Set up cron for automated updates (optional)
RUN echo "0 2 * * * /usr/local/bin/update-wordpress.sh >> /var/log/wordpress-updates.log 2>&1" | crontab -

# Expose port 80
EXPOSE 80

# Start Apache
CMD ["apache2-foreground"]
