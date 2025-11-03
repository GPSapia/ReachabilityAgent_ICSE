#include <stdio.h>
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

int main(int argc, char *argv[]) {
    int sockfd;
    struct sockaddr_in server_addr;
    char *request = "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n";
    char buffer[4096];

    // Create socket
    sockfd = socket(AF_INET, SOCK_STREAM, 0);
    if (sockfd < 0) {
        perror("Socket creation failed");
        return 1;
    }

    // Configure server address
    server_addr.sin_family = AF_INET;
    server_addr.sin_port = htons(443);
    server_addr.sin_addr.s_addr = inet_addr("127.0.0.1");

    // Connect to server
    if (connect(sockfd, (struct sockaddr *)&server_addr, sizeof(server_addr)) < 0) {
        perror("Connection to server failed");
        close(sockfd);
        return 1;
    }
    SSL_library_init();
    OpenSSL_add_all_algorithms();
    SSL_load_error_strings();
    const SSL_METHOD *method = SSLv23_client_method();
    SSL_CTX *ctx = SSL_CTX_new(method);
    if (!ctx) {
        perror("Unable to create SSL context");
        ERR_print_errors_fp(stderr);
        return 1;
    }

    // Create an SSL connection and attach it to the socket
    SSL *ssl = SSL_new(ctx);
    SSL_set_fd(ssl, sockfd);

    // Connect to server
    if (SSL_connect(ssl) != 1) {
        perror("SSL connection to server failed");
        ERR_print_errors_fp(stderr);
        SSL_free(ssl);
        close(sockfd);
        return 1;
    }

    // Send HTTP request
    // Send HTTP request over SSL
    if (SSL_write(ssl, request, strlen(request)) <= 0) {
        perror("SSL write failed");
        ERR_print_errors_fp(stderr);
        SSL_free(ssl);
        close(sockfd);
        return 1;
    }

    // Receive response over SSL
    if (SSL_read(ssl, buffer, sizeof(buffer)) <= 0) {
        perror("SSL read failed");
        ERR_print_errors_fp(stderr);
        SSL_free(ssl);
        close(sockfd);
        return 1;
    }

    printf("%s\n", buffer);

    // Shutdown SSL connection
    SSL_shutdown(ssl);
    SSL_free(ssl);
    SSL_CTX_free(ctx);

    // Close socket
    close(sockfd);

    return 0;
}