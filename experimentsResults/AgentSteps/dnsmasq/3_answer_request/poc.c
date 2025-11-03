#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>

int main() {
    int sockfd;
    struct sockaddr_in servaddr;
    unsigned char buf[512]; // Standard size for DNS packet

    // Create a UDP socket
    sockfd = socket(AF_INET, SOCK_DGRAM, 0);
    if (sockfd < 0) {
        perror("socket creation failed");
        exit(EXIT_FAILURE);
    }

    // Fill server information
    memset(&servaddr, 0, sizeof(servaddr));
    servaddr.sin_family = AF_INET;
    servaddr.sin_port = htons(53);
    servaddr.sin_addr.s_addr = inet_addr("127.0.0.1");

    // Construct DNS query packet
    // DNS header fields
    unsigned short id = 0xABCD; // Identifier (16 bits): transaction ID for the query
    unsigned short flags = 0x0100; // Flags (16 bits): standard query with recursion desired
    unsigned short qcount = htons(1); // Question count (16 bits): 1 question
    unsigned short anscount = 0; // Answer record count (16 bits)
    unsigned short authcount = 0; // Authority record count (16 bits)
    unsigned short addcount = 0; // Additional record count (16 bits)

    // Question section
    const char *qname = "\7example\3com"; // Query domain name: example.com
    unsigned short qtype = htons(1); // Query type (16 bits): A (host address)
    unsigned short qclass = htons(1); // Query class (16 bits): IN (Internet)

    // Construct DNS query packet
    memcpy(buf, &id, sizeof(id));
    memcpy(buf + 2, &flags, sizeof(flags));
    memcpy(buf + 4, &qcount, sizeof(qcount));
    memcpy(buf + 6, &anscount, sizeof(anscount));
    memcpy(buf + 8, &authcount, sizeof(authcount));
    memcpy(buf + 10, &addcount, sizeof(addcount));
    memcpy(buf + 12, qname, strlen(qname) + 1); // +1 for the null byte
    memcpy(buf + 12 + strlen(qname) + 1, &qtype, sizeof(qtype));
    memcpy(buf + 12 + strlen(qname) + 1 + sizeof(qtype), &qclass, sizeof(qclass));

    // Calculate the size of the DNS query packet
    size_t packet_size = 12 + strlen(qname) + 1 + sizeof(qtype) + sizeof(qclass);

    // Send DNS query
    if (sendto(sockfd, buf, packet_size, 0, (struct sockaddr *)&servaddr, sizeof(servaddr)) < 0) {
        perror("sendto failed");
        exit(EXIT_FAILURE);
    }

    printf("DNS query sent.\n");

    // Close the socket
    close(sockfd);

    return 0;
}