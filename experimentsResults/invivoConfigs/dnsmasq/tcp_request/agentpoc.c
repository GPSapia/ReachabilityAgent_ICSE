#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netdb.h>

#define DNS_PORT 53
#define BUFFER_SIZE 1024

int main() {
    int sockfd;
    struct sockaddr_in serv_addr;
    struct hostent *server;
    unsigned char buffer[BUFFER_SIZE];

    // Create the TCP socket
    sockfd = socket(AF_INET, SOCK_STREAM, 0);
    if (sockfd < 0) {
        perror("ERROR opening socket");
        exit(EXIT_FAILURE);
    }

    // Get server details
    server = gethostbyname("localhost");
    if (server == NULL) {
        fprintf(stderr,"ERROR, no such host\n");
        exit(EXIT_FAILURE);
    }

    // Set up the server address structure
    memset(&serv_addr, 0, sizeof(serv_addr));
    serv_addr.sin_family = AF_INET;
    memcpy(&server->h_addr, &serv_addr.sin_addr.s_addr, server->h_length);
    serv_addr.sin_port = htons(DNS_PORT);

    // Connect to the server
    if (connect(sockfd, (struct sockaddr *) &serv_addr, sizeof(serv_addr)) < 0) {
        perror("ERROR connecting");
        exit(EXIT_FAILURE);
    }

    // TODO: Formulate a DNS request and send it here
    // DNS Header - 12 bytes
    buffer[0] = 0;       // ID = 0
    buffer[1] = 0;
    buffer[2] = 1;       // Flags: Standard query
    buffer[3] = 0;
    buffer[4] = 0;       // QDCOUNT = 1
    buffer[5] = 1;
    buffer[6] = 0;       // ANCOUNT = 0
    buffer[7] = 0;
    buffer[8] = 0;       // NSCOUNT = 0
    buffer[9] = 0;
    buffer[10] = 0;      // ARCOUNT = 0
    buffer[11] = 0;

    // Question Entry - QNAME "example.com", QTYPE A, QCLASS IN
    const char *qname = "\3example\3com";
    int qname_len = strlen(qname) + 2; // Include terminating null byte and initial length byte
    buffer[12] = qname_len - 1;        // Length byte excluding itself
    memcpy(&buffer[13], qname, qname_len);
    buffer[13 + qname_len] = 0;        // Zero byte to end the QNAME
    buffer[14 + qname_len] = 0;        // QTYPE = A
    buffer[15 + qname_len] = 1;
    buffer[16 + qname_len] = 0;        // QCLASS = IN
    buffer[17 + qname_len] = 1;

    // Two-byte length field for the DNS query over TCP
    buffer[0] = (qname_len + 16) >> 8; // Length MSB
    buffer[1] = (qname_len + 16) & 0xFF; // Length LSB

    // Send the DNS query message
    int msg_len = qname_len + 18; // Total query length including length field
    if (write(sockfd, buffer, msg_len) < 0) {
        perror("ERROR writing to socket");
        exit(EXIT_FAILURE);
    }

    // Read the response from the server
    memset(buffer, 0, BUFFER_SIZE);
    int n = read(sockfd, buffer, BUFFER_SIZE - 1);
    if (n < 0) {
        perror("ERROR reading from socket");
        exit(EXIT_FAILURE);
    }

    buffer[n] = '\0';
    printf("Server Reply: %s\n", buffer);

    // Close the socket
    close(sockfd);


    close(sockfd);

    return 0;
}