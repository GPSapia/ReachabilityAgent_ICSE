/*
	This is one of those cases where the agent forgot stdio, but this did not manifest itself because we
	inject our header for coverage at runtime
*/
#include <string.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <stdint.h>
#include <nghttp2/nghttp2.h>
ssize_t send_callback(nghttp2_session *session, const uint8_t *data, size_t length, int flags, void *user_data) {
    int sockfd = *(int *)user_data;
    ssize_t written = send(sockfd, data, length, 0);
    if (written == -1) {
        perror("send failed");
    }
    return written;
}
#define MAKE_NV(NAME, VALUE) {                                          \
    (uint8_t *)NAME, (uint8_t *)VALUE, sizeof(NAME) - 1, sizeof(VALUE) - 1, \
    NGHTTP2_NV_FLAG_NONE                                                \
}
int main() {
    int sockfd;
    struct sockaddr_in servaddr;

    /* Create and setup socket code here ... */
    // Create socket
    sockfd = socket(AF_INET, SOCK_STREAM, 0);
    if (sockfd == -1) {
        perror("socket creation failed");
        exit(EXIT_FAILURE);
    }

    memset(&servaddr, 0, sizeof(servaddr));

    // Assign IP, PORT
    servaddr.sin_family = AF_INET;
    servaddr.sin_addr.s_addr = inet_addr("127.0.0.1");

    servaddr.sin_port = htons(8080); // Updated port for HTTP/2 without SSL
    // Connect to server
    if (connect(sockfd, (struct sockaddr *)&servaddr, sizeof(servaddr)) != 0) {
        perror("connection with the server failed");
        exit(EXIT_FAILURE);
    }

    /* Initialize nghttp2 library */
    nghttp2_session *session;
    nghttp2_session_callbacks *callbacks;

    nghttp2_session_callbacks_new(&callbacks);
    nghttp2_session_callbacks_set_send_callback(callbacks, send_callback);

    if (nghttp2_session_client_new(&session, callbacks, &sockfd)) {
        fprintf(stderr, "Error: nghttp2_session_client_new\n");
        exit(EXIT_FAILURE);
    }

    /* Construct HTTP/2 headers */
    nghttp2_nv hdrs[] = {
        MAKE_NV(":method", "GET"),
        MAKE_NV(":scheme", "https"),
        MAKE_NV(":authority", "localhost"),
        MAKE_NV(":path", "/")
    };

    /* Send headers frame */
    int stream_id = nghttp2_submit_headers(session, NGHTTP2_FLAG_END_STREAM, -1, NULL, hdrs, sizeof(hdrs) / sizeof(hdrs[0]), NULL);
    if (stream_id < 0) {
        fprintf(stderr, "Error: nghttp2_submit_headers\n");
        exit(EXIT_FAILURE);
    }

    nghttp2_session_send(session);

    /* Clean up */
    nghttp2_session_del(session);
    nghttp2_session_callbacks_del(callbacks);

    // Close the socket
    close(sockfd);

    return 0;
}