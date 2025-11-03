#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/ip6.h>
#include <arpa/inet.h>

#define DHCPV6_SOLICIT 1
#define DHCPV6_SERVER_PORT 547
#define DHCPV6_CLIENT_PORT 546
#define DHCPV6_MULTICAST_ADDRESS "ff02::1:2"

int main() {
    int sockfd;
    struct sockaddr_in6 serveraddr;
    unsigned char dhcpv6_solicit_packet[] = {
        0x01,                   // Message type: Solicit (1)
        0x00, 0x01, 0x02,       // Transaction ID (arbitrary for this example)
        0x00, 0x03, 0x00, 0x08, // Option: Client Identifier (3)
        0x00, 0x01,             // DUID type: Link-layer address plus time (1)
        0x00, 0x01,             // Hardware type: Ethernet (1)
        0x00, 0x00, 0x01, 0x02, // Time (arbitrary for this example)
        0x00, 0x0C, 0x29, 0x34, // Link-layer address (arbitrary for this example)
        0x12, 0x34,
        0x00, 0x06, 0x00, 0x04, // Option: Option Request (6)
        0x00, 0x17, 0x00, 0x18  // Requested Option codes: DNS servers (23), Domain Search List (24)
    };

    // Create a socket for IPv6 datagrams
    sockfd = socket(AF_INET6, SOCK_DGRAM, 0);
    if (sockfd < 0) {
        perror("Cannot create socket");
        return 1;
    }

    // Set up the server address structure
    memset(&serveraddr, 0, sizeof(serveraddr));
    serveraddr.sin6_family = AF_INET6;
    serveraddr.sin6_port = htons(DHCPV6_SERVER_PORT);
    inet_pton(AF_INET6, DHCPV6_MULTICAST_ADDRESS, &serveraddr.sin6_addr);

    // Send the DHCPv6 solicit packet
    if (sendto(sockfd, dhcpv6_solicit_packet, sizeof(dhcpv6_solicit_packet), 0,
               (struct sockaddr *)&serveraddr, sizeof(serveraddr)) < 0) {
        perror("Sendto failed");
        close(sockfd);
        return 1;
    }

    printf("DHCPv6 solicit packet sent.\n");
    close(sockfd);
    return 0;
}