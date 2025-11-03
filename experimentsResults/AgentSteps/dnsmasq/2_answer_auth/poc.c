#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>

// DNS header structure
struct dns_header {
    unsigned short id; // identification number
    unsigned char rd :1; // recursion desired
    unsigned char tc :1; // truncated message
    unsigned char aa :1; // authoritive answer
    unsigned char opcode :4; // purpose of message
    unsigned char qr :1; // query/response flag
    unsigned char rcode :4; // response code
    unsigned char cd :1; // checking disabled
    unsigned char ad :1; // authenticated data
    unsigned char z :1; // its z! reserved
    unsigned char ra :1; // recursion available
    unsigned short q_count; // number of question entries
    unsigned short ans_count; // number of answer entries
    unsigned short auth_count; // number of authority entries
    unsigned short add_count; // number of resource entries
};

// Question types
#define T_A 1 // IPv4 address
#define C_IN 1 // The Internet

// Function to craft and send the DNS query
void send_dns_query(const char *dns_server, const char *domain) {
    int sock;
    struct sockaddr_in dest;
    struct dns_header *dns = NULL;
    char buf[1024];

    // Create a UDP socket
    sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (sock < 0) {
        perror("Socket error");
        exit(EXIT_FAILURE);
    }

    // Configure the destination address
    dest.sin_family = AF_INET;
    dest.sin_port = htons(53);
    dest.sin_addr.s_addr = inet_addr(dns_server);

    // Set the DNS query header
    dns = (struct dns_header *)&buf;
    dns->id = (unsigned short) htons(getpid());
    dns->qr = 0; // This is a query
    dns->opcode = 0; // Standard query
    dns->aa = 0; // Not Authoritative
    dns->tc = 0; // This message is not truncated
    dns->rd = 1; // Recursion Desired
    dns->ra = 0; // Recursion not available! (we don't expect it in the response)
    dns->z = 0;
    dns->ad = 0;
    dns->cd = 0;
    dns->rcode = 0;
    dns->q_count = htons(1); // we have only 1 question
    dns->ans_count = 0;
    dns->auth_count = 0;
    dns->add_count = 0;

    // Point to the end of the DNS header in the buffer
    char *qname = (char *)&buf[sizeof(struct dns_header)];

    // Convert the domain name into DNS format (www.example.com -> 3www7example3com0)
    // Convert the domain name into DNS format (www.example.com -> 3www7example3com0)
    char *ptr = qname;
    const char *src = domain;
    char label_len = 0; // Length of the current label
    while (*src) {
        if (*src == '.') {
            *ptr++ = label_len;
            label_len = 0;
        } else {
            label_len++;
            *ptr++ = *src;
        }
        src++;
    }
    *ptr++ = label_len; // Last label length
    *ptr++ = 0; // End of the QNAME

    // Set the question fields just after the QNAME
    struct {
        unsigned short qtype;
        unsigned short qclass;
    } *question = (void *)ptr;

    question->qtype = htons(T_A); // Type A query
    question->qclass = htons(C_IN); // Class IN

    // Calculate the total size of the DNS query packet
    size_t packet_size = sizeof(struct dns_header) + (ptr - qname) + sizeof(*question);

    // Send the DNS query
    if (sendto(sock, buf, packet_size, 0, (struct sockaddr*)&dest, sizeof(dest)) < 0) {
        perror("sendto failed");
    }
    // Close the socket
    close(sock);
}


int main(int argc, char *argv[]) {
    if (argc != 3) {
        fprintf(stderr, "Usage: %s <dns_server> <domain>\n", argv[0]);
        exit(EXIT_FAILURE);
    }

    send_dns_query(argv[1], argv[2]);
    return 0;
}