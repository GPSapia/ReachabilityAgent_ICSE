#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

#define SERVER_PORT 67 // Standard port for DHCP server
#define CLIENT_PORT 68 // Standard port for DHCP client

int main() {
    // Socket setup and DHCP packet creation will be added here
    int sockfd;
    struct sockaddr_in serveraddr;

    // Create a socket
    if ((sockfd = socket(AF_INET, SOCK_DGRAM, 0)) < 0) {
        perror("Cannot create socket\n");
        return 1;
    }
    
    // Fill in the server address struct
    memset(&serveraddr, 0, sizeof(serveraddr));
    serveraddr.sin_family = AF_INET;
    serveraddr.sin_port = htons(SERVER_PORT);
    serveraddr.sin_addr.s_addr = htonl(INADDR_BROADCAST);
    
    // Enable broadcast on the socket
    int broadcastEnable=1;
    if (setsockopt(sockfd, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, sizeof(broadcastEnable)) < 0)
    {
        perror("Error in setting Broadcast option");
        close(sockfd);
        return 1;
    }
    struct dhcphdr {
        uint8_t op;           // Message op code / message type
        uint8_t htype;        // Hardware address type
        uint8_t hlen;         // Hardware address length
        uint8_t hops;         // Hops
        uint32_t xid;         // Transaction ID
        uint16_t secs;        // Seconds elapsed
        uint16_t flags;       // Flags
        uint32_t ciaddr;      // Client IP address
        uint32_t yiaddr;      // 'Your' (client) IP address
        uint32_t siaddr;      // Next server IP address
        uint32_t giaddr;      // Relay agent IP address
        unsigned char chaddr[16]; // Client hardware address
        char sname[64];       // Server name
        char file[128];       // Boot file name
        unsigned char options[312]; // Options area
    } __attribute__((packed));

    struct dhcphdr dhcp_discover = {
        .op = 1, // BOOTREQUEST
        .htype = 1, // Hardware type is Ethernet
        .hlen = 6, // Hardware address length
        .hops = 0,
        .xid = htonl(0x3903f326), // Transaction ID
        .secs = htons(0),
        .flags = htons(0x8000), // Broadcast flag
        // other fields are initialized to 0
    };

    unsigned char chaddr[6] = { 0x00, 0x0c, 0x29, 0x48, 0x7b, 0xe1 }; // Client's MAC address
    memcpy(dhcp_discover.chaddr, chaddr, sizeof(chaddr));

    unsigned char cookie[] = { 0x63, 0x82, 0x53, 0x63 }; // DHCP magic cookie
    memcpy(dhcp_discover.options, cookie, sizeof(cookie));

    int optionptr = sizeof(cookie);
    dhcp_discover.options[optionptr++] = 0x35; // DHCP Message Type option
    dhcp_discover.options[optionptr++] = 0x01; // Length byte
    dhcp_discover.options[optionptr++] = 0x01; // DHCPDISCOVER
    dhcp_discover.options[optionptr++] = 0xff; // End Option

    // Send the DHCPDISCOVER packet
    if (sendto(sockfd, &dhcp_discover, sizeof(dhcp_discover), 0, (struct sockaddr *)&serveraddr, sizeof(serveraddr)) < 0) {
        perror("sendto failed");
        close(sockfd);
        return -1;
    }

    printf("DHCPDISCOVER packet sent successfully\n");
    close(sockfd);
    return 0;
}