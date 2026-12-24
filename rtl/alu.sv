module alu #(
    parameter WIDTH=32
) (
    input logic[WIDTH-1:0] a,
    input logic[WIDTH-1:0] b,
    input logic[3:0]opcode,

    output logic[WIDTH-1:0]result,
    output logic carry,
    output logic zero,
    output logic overflow,
    output logic negative
);

logic[WIDTH:0] sum;


typedef enum logic[3:0]{ ADD,SUB,AND,OR,XOR,SLL,SRL,SRA,SLT,SLTU,PASS_A,PASS_B } opcode_t;


always_comb begin
    result   = '0;
    sum      = '0;
    carry    = 1'b0;
    overflow = 1'b0;
    case (opcode)
      
        ADD:begin
           sum = a+b;
           result=sum[WIDTH-1:0];
           carry = (sum[WIDTH]);
          if((a[WIDTH-1]==b[WIDTH-1])&&result[WIDTH-1]!=a[WIDTH-1])begin
    overflow =1;

 end

        end

        SUB:begin
            sum= a+(~b)+1;
            result=sum[WIDTH-1:0];
           carry = (sum[WIDTH]);
           if((a[WIDTH-1]!=b[WIDTH-1])&&result[WIDTH-1]!=a[WIDTH-1])begin
    overflow =1;

 end

        end
        AND: begin
            result = a&b;

        end
        OR: begin
            result = a|b;
        end

        XOR :begin 
            result = a^b;
        end
        SLL:begin
            result = a << b[$clog2(WIDTH)-1:0];
        end
        SRL:begin
            result = a >> b[$clog2(WIDTH)-1:0];
        end

        SRA:begin
        result =$signed(a)>>>b[$clog2(WIDTH)-1:0];
        end

        SLT:begin
            result = ($signed(a)<$signed(b));
        end

        SLTU:begin
            result = (a<b);
        end

        PASS_A:begin
            result = a;
        end

        PASS_B:begin
            result = b;
            end
     
        
        default: begin
           result =0;
           carry=0;
           zero=1;
           overflow=0;
           negative=0;
        end
    endcase
    zero = (result==0);
 negative =(result[WIDTH-1]);
end

 
endmodule
