# frozen_string_literal: true

# Licensed to the Software Freedom Conservancy (SFC) under one
# or more contributor license agreements.  See the NOTICE file
# distributed with this work for additional information
# regarding copyright ownership.  The SFC licenses this file
# to you under the Apache License, Version 2.0 (the
# "License"); you may not use this file except in compliance
# with the License.  You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing,
# software distributed under the License is distributed on an
# "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
# KIND, either express or implied.  See the License for the
# specific language governing permissions and limitations
# under the License.

require File.expand_path('../../spec_helper', __dir__)
require_relative 'network_spec_support'

module Selenium
  module WebDriver
    describe Network::AuthenticationChallenge do
      include NetworkSpecSupport

      let(:connection) { NetworkSpecSupport::RecordingConnection.new }
      let(:challenge) do
        described_class.new(typed('network.authRequired', auth_required(url: 'https://example.com/secure')),
                            BiDi::Protocol::Network.new(connection))
      end

      def answers
        connection.sent('network.continueWithAuth').map { |payload| payload[:params] }
      end

      it 'reads the request that was challenged' do
        expect(challenge).to have_attributes(id: 'request-1', url: 'https://example.com/secure')
      end

      it 'reads the request hash as it did' do
        expect(challenge.request).to include('request' => 'request-1', 'url' => 'https://example.com/secure',
                                             'method' => 'GET')
      end

      it 'sends the credentials it is answered with' do
        challenge.authenticate(username: 'user', password: 'pass')

        expect(answers).to eq([{'request' => 'request-1', 'action' => 'provideCredentials',
                                'credentials' => {'type' => 'password', 'username' => 'user', 'password' => 'pass'}}])
        expect(challenge).to be_answered
      end

      it 'deprecates a positional username and password, still answering with them' do
        expect { challenge.authenticate('user', 'pass') }.to have_deprecated(:network_auth_authenticate)
        expect(answers.first).to include('credentials' => include('username' => 'user', 'password' => 'pass'))
      end

      it 'deprecates skip, which leaves the challenge unanswered as returning does' do
        expect { challenge.skip }.to have_deprecated(:network_auth_skip)
        expect(answers).to be_empty
        expect(challenge).not_to be_answered
      end

      it 'raises when answered a second time, sending only the first answer' do
        challenge.cancel

        expect { challenge.authenticate(username: 'user', password: 'pass') }
          .to raise_error(Error::WebDriverError, /already answered/)
        expect(answers).to eq([{'request' => 'request-1', 'action' => 'cancel'}])
      end

      it 'raises an answer the browser refuses, leaving the challenge open to another answer' do
        connection.errors['network.continueWithAuth'] = 'unknown error'

        expect { challenge.cancel }.to raise_error(Error::UnknownError)
        expect(challenge).not_to be_answered

        connection.errors.clear
        challenge.authenticate(username: 'user', password: 'pass')

        expect(answers.map { |answer| answer['action'] }).to eq(%w[cancel provideCredentials])
      end

      it 'warns instead of raising when the request is gone, which settles the challenge' do
        connection.errors['network.continueWithAuth'] = 'no such request'

        expect { challenge.cancel }.to have_warning(:network, %r{request for https://example\.com/secure is gone})
        expect(challenge).to be_answered
      end
    end
  end
end
